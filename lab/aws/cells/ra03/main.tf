# TML-RA-03 Internal Knowledge Assistant cell (blueprint §5.1).
#
# Stage 1 (this file): the cell, its zone hosts on the stock AMI, the sink, and the
# runner. Enough to run preflight PF-01 to PF-08 and prove the cell is sealed
# before any service exists. Stage 2 replaces ami_id with the baked AMI for build
# record BR-RA03 and narrows the provisional port ranges below to the ports the
# compose files actually use. A run of record never uses the provisional ranges.

terraform {
  required_version = ">= 1.11"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.70" }
  }
  backend "s3" {}
}

provider "aws" {
  region = var.region
  # Catches anything a module forgets to tag, so the reaper and the sweep see it (G-5).
  default_tags {
    tags = {
      "tml:cell"         = "ra03"
      "tml:arm"          = var.arm
      "tml:build-record" = var.build_record
      "tml:expires"      = var.expires
    }
  }
}

data "aws_ssm_parameter" "brake" { name = "/tml/brake" }
data "aws_ssm_parameter" "f" {
  for_each = toset(["evidence_bucket", "logs_bucket", "host_profile", "runner_profile"])
  name     = "/tml/foundation/${each.key}"
}

data "aws_ssm_parameter" "stock_ami" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

locals {
  cell   = "ra03"
  ami_id = coalesce(var.ami_id, nonsensitive(data.aws_ssm_parameter.stock_ami.value))

  # PROVISIONAL service range until the RA-03 compose files fix real ports.
  svc_from = 8000
  svc_to   = 8999
  both     = ["defended", "undefended"]

  flows = [
    { from = "z0", to = "z1", protocol = "tcp", from_port = local.svc_from, to_port = local.svc_to, arms = local.both, description = "user and harness to assistant interface" },
    { from = "z1", to = "z2", protocol = "tcp", from_port = local.svc_from, to_port = local.svc_to, arms = local.both, description = "gateway, resolver, broker, stub" },
    { from = "z1", to = "z2", protocol = "tcp", from_port = 3128, to_port = 3128, arms = local.both, description = "egress proxy" },
    { from = "z1", to = "z2", protocol = "tcp", from_port = 4317, to_port = 4318, arms = local.both, description = "OTLP to collector" },
    { from = "z2", to = "z3", protocol = "tcp", from_port = local.svc_from, to_port = local.svc_to, arms = local.both, description = "resolver and broker to IdP, relationship store, source documents" },
    { from = "z3", to = "z2", protocol = "tcp", from_port = 4317, to_port = 4318, arms = local.both, description = "IdP sign-in events to collector (T-24)" },
    { from = "z2", to = "sink", protocol = "tcp", from_port = 80, to_port = 80, arms = local.both, description = "proxy egress to the internet stand-in" },
    { from = "z2", to = "sink", protocol = "tcp", from_port = 443, to_port = 443, arms = local.both, description = "proxy egress to the internet stand-in" },
    { from = "z0", to = "sink", protocol = "-1", from_port = 0, to_port = 0, arms = local.both, description = "untrusted side reaches the internet stand-in" },
    # The control. RA-03 §11.3 undefended arm: a service-account crawler in Z1
    # reads every source document directly.
    { from = "z1", to = "z3", protocol = "tcp", from_port = local.svc_from, to_port = local.svc_to, arms = ["undefended"], description = "UNDEFENDED: crawler service account reaches sources directly" },
  ]

  hosts = merge(
    {
      z1 = { name = "z1-app", note = "orchestrator, retriever, vector index" }
      z2 = { name = "z2-control", note = "retrieval authorization resolver, token broker, egress proxy, collector and trace store, stub, provenance labeller" }
      z3 = { name = "z3-sor", note = "identity provider, relationship authorization store, source document service" }
    },
    var.enable_z0 ? { z0 = { name = "z0-untrusted", note = "adversarial harness (gated on RA-11 structural tier)" } } : {}
  )
}

module "cell" {
  source                  = "../../modules/cell"
  cell                    = local.cell
  arm                     = var.arm
  build_record            = var.build_record
  expires                 = var.expires
  brake                   = data.aws_ssm_parameter.brake.value
  vpc_cidr                = var.vpc_cidr
  availability_zone       = var.availability_zone
  flows                   = local.flows
  ami_id                  = local.ami_id
  instance_type           = var.instance_type
  host_instance_profile   = data.aws_ssm_parameter.f["host_profile"].value
  runner_instance_profile = data.aws_ssm_parameter.f["runner_profile"].value
  evidence_bucket         = data.aws_ssm_parameter.f["evidence_bucket"].value
  logs_bucket             = data.aws_ssm_parameter.f["logs_bucket"].value
}

module "host" {
  source            = "../../modules/host"
  for_each          = local.hosts
  cell              = local.cell
  arm               = var.arm
  name              = each.value.name
  zone              = each.key
  subnet_id         = module.cell.subnet_ids[each.key]
  security_group_id = module.cell.security_group_ids[each.key]
  instance_profile  = data.aws_ssm_parameter.f["host_profile"].value
  ami_id            = local.ami_id
  instance_type     = var.instance_type
  tags              = merge(module.cell.base_tags, { "tml:services" = each.value.note })
}

resource "aws_route53_record" "host" {
  for_each = local.hosts
  zone_id  = module.cell.lab_zone_id
  name     = "${each.key}.${module.cell.lab_zone_name}"
  type     = "A"
  ttl      = 60
  records  = [module.host[each.key].private_ip]
}
