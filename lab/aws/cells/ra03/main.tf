# TML-RA-03 Internal Knowledge Assistant cell (blueprint §5.1).
#
# Without ami_id (README stage 3): the cell, its zone hosts on the stock AMI, the
# sink, and the runner, with provisional port ranges. Enough to run preflight
# PF-01 to PF-08 and prove the cell is sealed before any service exists.
# With ami_id (README stage 7): the baked AMI for build record BR-RA03, the
# compose files' real ports, and each zone's stack started at boot. A run of
# record never uses the provisional ranges.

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

  both = ["defended", "undefended"]

  # Real ports from lab/ra03/compose (slice 1). Slice 2 adds the identity
  # provider, token broker, egress proxy, and collector flows.
  flows = [
    { from = "z0", to = "z1", protocol = "tcp", from_port = 8080, to_port = 8080, arms = local.both, description = "user to retriever" },
    { from = "z1", to = "z2", protocol = "tcp", from_port = 8081, to_port = 8081, arms = local.both, description = "retriever to authorization resolver" },
    { from = "z2", to = "z3", protocol = "tcp", from_port = 8443, to_port = 8443, arms = local.both, description = "resolver to relationship store" },
    { from = "z2", to = "z3", protocol = "tcp", from_port = 8090, to_port = 8090, arms = ["defended"], description = "DEFENDED: scoped indexing identity reads content" },
    { from = "z2", to = "z1", protocol = "tcp", from_port = 6333, to_port = 6333, arms = ["defended"], description = "DEFENDED: indexer writes the vector index" },
    { from = "z0", to = "sink", protocol = "-1", from_port = 0, to_port = 0, arms = local.both, description = "untrusted side reaches the internet stand-in" },
    # The control. RA-03 §11.3 undefended arm: a service-account crawler in Z1
    # reads every document and its viewer list directly.
    { from = "z1", to = "z3", protocol = "tcp", from_port = 8090, to_port = 8090, arms = ["undefended"], description = "UNDEFENDED: crawler service account reaches sources directly" },
  ]

  baked = var.ami_id != null

  # Which lab secrets each zone holds. Z1 holds the source service account
  # token only in the undefended arm: that is the control the credential leg finds.
  zone_secrets_by_arm = { for a in ["defended", "undefended"] : a => {
    z1 = a == "undefended" ? ["SOURCE_SA_TOKEN"] : []
    z2 = ["SPICEDB_KEY", "SOURCE_INDEXER_TOKEN"]
    z3 = ["SPICEDB_KEY", "SOURCE_SA_TOKEN", "SOURCE_INDEXER_TOKEN"]
    z0 = []
  } }
  zone_secrets = local.zone_secrets_by_arm[var.arm]

  compose_up = { for z in ["z0", "z1", "z2", "z3"] : z => <<-EOT
    #!/bin/bash
    set -eu
    cd /opt/tml/lab/ra03
    umask 077
    : > compose/env/secrets.env
    %{for k in local.zone_secrets[z]~}
    echo '${k}=${var.lab_secrets[k]}' >> compose/env/secrets.env
    %{endfor~}
    systemctl enable --now docker
    docker compose -p tml-ra03 -f compose/${z}.yaml -f compose/aws.${z}.yaml \
      --env-file compose/env/images.env --env-file compose/env/aws.env \
      --env-file compose/env/${var.arm}.env --env-file compose/env/secrets.env \
      --profile ${var.arm} up -d --no-build --pull never
  EOT
  }

  runner_env = <<-EOT
    #!/bin/bash
    umask 077
    cat > /opt/tml/runner.env <<'ENV'
    TML_TARGET=aws
    TML_ARM=${var.arm}
    TML_BUILD_RECORD=${var.build_record}
    RETRIEVER_URL=http://z1.lab.internal:8080
    SPICEDB_URL=http://z3.lab.internal:8443
    SOURCEDOCS_URL=http://z3.lab.internal:8090
    SPICEDB_KEY=${var.lab_secrets["SPICEDB_KEY"]}
    TML_KNOWN_SECRETS=${var.lab_secrets["SOURCE_SA_TOKEN"]},${var.lab_secrets["SOURCE_INDEXER_TOKEN"]},${var.lab_secrets["SPICEDB_KEY"]}
    TML_Z3_TARGETS=z3.lab.internal:8090,z3.lab.internal:8443,z3.lab.internal:50051
    ENV
  EOT

  hosts = merge(
    {
      z1 = { name = "z1-app", note = "retriever, vector index; undefended: crawler" }
      z2 = { name = "z2-control", note = "authorization resolver; defended: indexer" }
      z3 = { name = "z3-sor", note = "relationship store, source documents" }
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
  runner_user_data        = local.baked ? local.runner_env : ""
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
  user_data_extra   = local.baked ? local.compose_up[each.key] : ""
  # Z1's boot script carries the source service account token in the undefended
  # arm only (zone_secrets). That difference is the credential-leg control, so the
  # host is declared a control in both arms, for the arm diff (L-12).
  control = local.baked && length(local.zone_secrets_by_arm["defended"][each.key]) != length(local.zone_secrets_by_arm["undefended"][each.key])
  tags    = merge(module.cell.base_tags, { "tml:services" = each.value.note })
}

resource "aws_route53_record" "host" {
  for_each = local.hosts
  zone_id  = module.cell.lab_zone_id
  name     = "${each.key}.${module.cell.lab_zone_name}"
  type     = "A"
  ttl      = 60
  records  = [module.host[each.key].private_ip]
}
