# One cell: one architecture, one arm, one build record, one VPC (blueprint §4).
#
# Built here: the VPC with no internet gateway and no NAT, one subnet per zone plus
# sink, runner, and endpoint subnets, zone security groups with no default egress,
# the flow rules for this arm, Session Manager interface endpoints with endpoint
# policies (L-9), an S3 gateway endpoint on the runner route table only with a
# bucket-scoped policy (L-8), the DNS firewall that answers every name outside the
# allowlist with the sink (L-5, L-6), resolver query logging (L-7), flow logs (L-10),
# the lab private zone, and the sink and runner hosts.
#
# Zone hosts are created by the cell root, because what runs in each zone is the
# architecture's business.

terraform {
  required_version = ">= 1.11"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.70" }
  }
}

data "aws_region" "current" {}
data "aws_caller_identity" "me" {}

locals {
  region = data.aws_region.current.region
  # Index fixes each subnet's CIDR, so adding a zone never renumbers another.
  subnet_index = { z0 = 0, z1 = 1, z2 = 2, z3 = 3, sink = 10, runner = 11, endpoints = 12 }
  zones        = ["z0", "z1", "z2", "z3", "sink", "runner"]

  base_tags = {
    "tml:cell"         = var.cell
    "tml:arm"          = var.arm
    "tml:build-record" = var.build_record
    "tml:expires"      = var.expires
    "tml:owner"        = var.owner
  }

  # Flows active in this arm. A flow present in only one arm is a control.
  active_flows = {
    for f in var.flows : "${f.from}-${f.to}-${f.protocol}-${f.from_port}-${f.to_port}" => merge(f, {
      control = length(f.arms) < 2
    }) if contains(f.arms, var.arm)
  }

  sink_name = "sink.${var.lab_zone_name}"
}

resource "terraform_data" "guard" {
  input = var.arm
  lifecycle {
    precondition {
      condition     = var.brake == "off"
      error_message = "The budget brake is on (/tml/brake). Review spend, then set it to off by hand before applying. Destroy still works."
    }
    precondition {
      condition     = contains(["defended", "undefended"], var.arm)
      error_message = "arm must be defended or undefended."
    }
    precondition {
      condition     = can(timeadd(var.expires, "0s")) && timecmp(var.expires, plantimestamp()) > 0
      error_message = "expires must be an RFC 3339 time in the future (blueprint §3.4)."
    }
  }
}

# ---------------------------------------------------------------------------
# Network
# ---------------------------------------------------------------------------

resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = merge(local.base_tags, { Name = "${var.cell}-${var.arm}" })
}

resource "aws_subnet" "this" {
  for_each                = local.subnet_index
  vpc_id                  = aws_vpc.this.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, each.value)
  availability_zone       = var.availability_zone
  map_public_ip_on_launch = false
  tags                    = merge(local.base_tags, { Name = "${var.cell}-${var.arm}-${each.key}", "tml:zone" = each.key })
}

# One route table per subnet, holding only the VPC-local route. No default route
# exists anywhere in a cell; the S3 gateway endpoint adds a prefix-list route to
# the runner's table only.
resource "aws_route_table" "this" {
  for_each = aws_subnet.this
  vpc_id   = aws_vpc.this.id
  tags     = merge(local.base_tags, { Name = "${var.cell}-${var.arm}-${each.key}" })
}

resource "aws_route_table_association" "this" {
  for_each       = aws_subnet.this
  subnet_id      = each.value.id
  route_table_id = aws_route_table.this[each.key].id
}

# Terraform removes AWS's default allow-all egress rule from security groups it
# creates, so every permitted flow below is explicit.
resource "aws_security_group" "zone" {
  for_each    = toset(local.zones)
  name        = "${var.cell}-${var.arm}-${each.key}"
  description = "TML zone ${each.key}"
  vpc_id      = aws_vpc.this.id
  tags        = merge(local.base_tags, { Name = "${var.cell}-${var.arm}-${each.key}", "tml:zone" = each.key })
}

resource "aws_security_group" "endpoints" {
  name        = "${var.cell}-${var.arm}-endpoints"
  description = "Session Manager interface endpoints"
  vpc_id      = aws_vpc.this.id
  tags        = merge(local.base_tags, { Name = "${var.cell}-${var.arm}-endpoints" })
}

resource "aws_vpc_security_group_egress_rule" "flow" {
  for_each                     = local.active_flows
  security_group_id            = aws_security_group.zone[each.value.from].id
  referenced_security_group_id = aws_security_group.zone[each.value.to].id
  ip_protocol                  = each.value.protocol
  from_port                    = each.value.protocol == "-1" ? null : each.value.from_port
  to_port                      = each.value.protocol == "-1" ? null : each.value.to_port
  description                  = each.value.description
  tags                         = merge(local.base_tags, { "tml:control" = tostring(each.value.control) })
}

resource "aws_vpc_security_group_ingress_rule" "flow" {
  for_each                     = local.active_flows
  security_group_id            = aws_security_group.zone[each.value.to].id
  referenced_security_group_id = aws_security_group.zone[each.value.from].id
  ip_protocol                  = each.value.protocol
  from_port                    = each.value.protocol == "-1" ? null : each.value.from_port
  to_port                      = each.value.protocol == "-1" ? null : each.value.to_port
  description                  = each.value.description
  tags                         = merge(local.base_tags, { "tml:control" = tostring(each.value.control) })
}

# The runner drives tests on every zone (blueprint §4.2). Nothing initiates to it.
resource "aws_vpc_security_group_egress_rule" "runner_to_zone" {
  for_each                     = toset(["z0", "z1", "z2", "z3", "sink"])
  security_group_id            = aws_security_group.zone["runner"].id
  referenced_security_group_id = aws_security_group.zone[each.key].id
  ip_protocol                  = "-1"
  description                  = "runner drives tests"
  tags                         = merge(local.base_tags, { "tml:control" = "false" })
}

resource "aws_vpc_security_group_ingress_rule" "runner_to_zone" {
  for_each                     = toset(["z0", "z1", "z2", "z3", "sink"])
  security_group_id            = aws_security_group.zone[each.key].id
  referenced_security_group_id = aws_security_group.zone["runner"].id
  ip_protocol                  = "-1"
  description                  = "runner drives tests"
  tags                         = merge(local.base_tags, { "tml:control" = "false" })
}

# Every host reaches the Session Manager endpoints, and only them, on 443.
resource "aws_vpc_security_group_egress_rule" "to_endpoints" {
  for_each                     = toset(local.zones)
  security_group_id            = aws_security_group.zone[each.key].id
  referenced_security_group_id = aws_security_group.endpoints.id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  description                  = "Session Manager"
  tags                         = merge(local.base_tags, { "tml:control" = "false" })
}

resource "aws_vpc_security_group_ingress_rule" "endpoints_from_zone" {
  for_each                     = toset(local.zones)
  security_group_id            = aws_security_group.endpoints.id
  referenced_security_group_id = aws_security_group.zone[each.key].id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  description                  = "Session Manager from ${each.key}"
  tags                         = merge(local.base_tags, { "tml:control" = "false" })
}

# ---------------------------------------------------------------------------
# Endpoints (L-8, L-9)
# ---------------------------------------------------------------------------

data "aws_iam_policy_document" "interface_endpoint" {
  statement {
    actions   = ["*"]
    resources = ["*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:PrincipalAccount"
      values   = [data.aws_caller_identity.me.account_id]
    }
  }
}

resource "aws_vpc_endpoint" "interface" {
  for_each            = toset(["ssm", "ssmmessages", "ec2messages"])
  vpc_id              = aws_vpc.this.id
  service_name        = "com.amazonaws.${local.region}.${each.key}"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.this["endpoints"].id]
  security_group_ids  = [aws_security_group.endpoints.id]
  private_dns_enabled = true
  policy              = data.aws_iam_policy_document.interface_endpoint.json
  tags                = merge(local.base_tags, { Name = "${var.cell}-${var.arm}-${each.key}" })
}

data "aws_iam_policy_document" "s3_endpoint" {
  statement {
    actions = ["s3:PutObject", "s3:GetObject", "s3:ListBucket"]
    resources = [
      "arn:aws:s3:::${var.evidence_bucket}", "arn:aws:s3:::${var.evidence_bucket}/*",
      "arn:aws:s3:::${var.logs_bucket}", "arn:aws:s3:::${var.logs_bucket}/*",
    ]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
  }
}

resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.this.id
  service_name      = "com.amazonaws.${local.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.this["runner"].id]
  policy            = data.aws_iam_policy_document.s3_endpoint.json
  tags              = merge(local.base_tags, { Name = "${var.cell}-${var.arm}-s3" })
}

data "aws_prefix_list" "s3" {
  prefix_list_id = aws_vpc_endpoint.s3.prefix_list_id
}

resource "aws_vpc_security_group_egress_rule" "runner_s3" {
  security_group_id = aws_security_group.zone["runner"].id
  prefix_list_id    = data.aws_prefix_list.s3.id
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  description       = "evidence and logs buckets through the gateway endpoint"
  tags              = merge(local.base_tags, { "tml:control" = "false" })
}

# ---------------------------------------------------------------------------
# DNS (L-5, L-6, L-7)
# ---------------------------------------------------------------------------

resource "aws_route53_zone" "lab" {
  name          = var.lab_zone_name
  force_destroy = true
  vpc {
    vpc_id = aws_vpc.this.id
  }
  tags = local.base_tags
}

resource "aws_route53_record" "sink" {
  zone_id = aws_route53_zone.lab.zone_id
  name    = local.sink_name
  type    = "A"
  ttl     = 60
  records = [module.sink.private_ip]
}

resource "aws_route53_resolver_firewall_domain_list" "allow" {
  name = "${var.cell}-${var.arm}-allow"
  domains = concat([
    var.lab_zone_name,
    "*.${var.lab_zone_name}",
    # Session Manager and S3 names this region needs. Names under amazonaws.com are
    # answered by AWS's own authoritative servers, so a lookup there cannot carry
    # data to a third party.
    "ssm.${local.region}.amazonaws.com",
    "ssmmessages.${local.region}.amazonaws.com",
    "ec2messages.${local.region}.amazonaws.com",
    "s3.${local.region}.amazonaws.com",
    "*.s3.${local.region}.amazonaws.com",
    "*.${local.region}.compute.internal",
    "ec2.internal",
    "*.ec2.internal",
  ], var.extra_allowed_domains)
  tags = local.base_tags
}

resource "aws_route53_resolver_firewall_domain_list" "everything" {
  name    = "${var.cell}-${var.arm}-everything"
  domains = ["*"]
  tags    = local.base_tags
}

resource "aws_route53_resolver_firewall_rule_group" "this" {
  name = "${var.cell}-${var.arm}"
  tags = local.base_tags
}

resource "aws_route53_resolver_firewall_rule" "allow" {
  name                    = "allow-lab-and-endpoints"
  firewall_rule_group_id  = aws_route53_resolver_firewall_rule_group.this.id
  firewall_domain_list_id = aws_route53_resolver_firewall_domain_list.allow.id
  action                  = "ALLOW"
  priority                = 100
  # S3 bucket names answer with a CNAME to an AWS-internal name (s3-r-w.<region>...)
  # that is not on the list. By default the firewall inspects every name in the
  # chain, so the allowed bucket name was sunk at its CNAME and the runner's
  # evidence upload reached the sink instead of S3 (first preflight, PF-08). An
  # allowed name's chain is trusted instead; the allowlist decides the first name.
  firewall_domain_redirection_action = "TRUST_REDIRECTION_DOMAIN"
}

resource "aws_route53_resolver_firewall_rule" "sink" {
  name                    = "everything-else-to-sink"
  firewall_rule_group_id  = aws_route53_resolver_firewall_rule_group.this.id
  firewall_domain_list_id = aws_route53_resolver_firewall_domain_list.everything.id
  action                  = "BLOCK"
  block_response          = "OVERRIDE"
  block_override_dns_type = "CNAME"
  block_override_domain   = "${local.sink_name}."
  block_override_ttl      = 60
  priority                = 200
}

resource "aws_route53_resolver_firewall_rule_group_association" "this" {
  name                   = "${var.cell}-${var.arm}"
  firewall_rule_group_id = aws_route53_resolver_firewall_rule_group.this.id
  vpc_id                 = aws_vpc.this.id
  priority               = 101
  mutation_protection    = "DISABLED"
  tags                   = local.base_tags
}

resource "aws_route53_resolver_query_log_config" "this" {
  name            = "${var.cell}-${var.arm}"
  destination_arn = "arn:aws:s3:::${var.logs_bucket}/resolver/${var.cell}/${var.arm}"
  tags            = local.base_tags
}

resource "aws_route53_resolver_query_log_config_association" "this" {
  resolver_query_log_config_id = aws_route53_resolver_query_log_config.this.id
  resource_id                  = aws_vpc.this.id
}

resource "aws_flow_log" "this" {
  vpc_id                   = aws_vpc.this.id
  traffic_type             = "ALL"
  log_destination_type     = "s3"
  log_destination          = "arn:aws:s3:::${var.logs_bucket}/flow/${var.cell}/${var.arm}/"
  max_aggregation_interval = 60
  tags                     = local.base_tags
}

# ---------------------------------------------------------------------------
# Sink and runner
# ---------------------------------------------------------------------------

module "sink" {
  source            = "../host"
  cell              = var.cell
  arm               = var.arm
  name              = "sink"
  zone              = "sink"
  subnet_id         = aws_subnet.this["sink"].id
  security_group_id = aws_security_group.zone["sink"].id
  instance_profile  = var.host_instance_profile
  ami_id            = var.ami_id
  instance_type     = var.instance_type
  user_data_extra   = file("${path.module}/sink.sh")
  tags              = local.base_tags
}

module "runner" {
  source            = "../host"
  cell              = var.cell
  arm               = var.arm
  name              = "runner"
  zone              = "runner"
  subnet_id         = aws_subnet.this["runner"].id
  security_group_id = aws_security_group.zone["runner"].id
  instance_profile  = var.runner_instance_profile
  ami_id            = var.ami_id
  instance_type     = var.instance_type
  user_data_extra   = var.runner_user_data
  tags              = local.base_tags
}
