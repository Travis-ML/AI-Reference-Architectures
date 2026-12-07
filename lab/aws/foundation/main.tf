# TML lab foundation (blueprint §3), layout B: one employer-provided lab account.
#
# What this root can and cannot enforce. The lab account cannot read or set the
# organization's service control policies, and Travis's own sign-in role is
# managed by the organization, so guardrails G-1 to G-5 cannot be imposed on the
# person running Terraform. They are enforced three other ways instead:
#   - the permissions boundary below, on every role the lab creates;
#   - validation in the cell and host modules (no internet gateway, NAT, or public
#     IP exists in any module; metadata v1 only where an arm declares it);
#   - detective rules that alert on the forbidden calls if anyone makes them.
# G-6 (evidence protection) is enforced by bucket policy and object lock.
# G-7 (budget brake) is the SSM brake flag, checked by every cell before apply.

terraform {
  required_version = ">= 1.11"
  required_providers {
    aws     = { source = "hashicorp/aws", version = "~> 6.70" }
    archive = { source = "hashicorp/archive", version = "~> 2.7" }
  }
  backend "s3" {}
}

provider "aws" {
  region = var.region
  default_tags {
    tags = {
      "tml:cell"  = "foundation"
      "tml:owner" = var.owner
    }
  }
}

data "aws_caller_identity" "me" {}
data "aws_partition" "p" {}

locals {
  account   = data.aws_caller_identity.me.account_id
  partition = data.aws_partition.p.partition
  prefix    = "tml-lab"
  # Lab-created roles all match this pattern; the boundary and bucket policies key on it.
  lab_role_pattern = "arn:${local.partition}:iam::${local.account}:role/${local.prefix}-*"
}

# ---------------------------------------------------------------------------
# Evidence (§3.3): object lock, governance mode. Never compliance mode.
# ---------------------------------------------------------------------------

resource "aws_s3_bucket" "evidence" {
  bucket              = "${local.prefix}-evidence-${local.account}-${var.region}"
  object_lock_enabled = true
  lifecycle { prevent_destroy = true }
}

resource "aws_s3_bucket_versioning" "evidence" {
  bucket = aws_s3_bucket.evidence.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_object_lock_configuration" "evidence" {
  bucket = aws_s3_bucket.evidence.id
  rule {
    default_retention {
      mode = "GOVERNANCE"
      days = var.evidence_retention_days
    }
  }
  depends_on = [aws_s3_bucket_versioning.evidence]
}

resource "aws_s3_bucket" "logs" {
  bucket = "${local.prefix}-logs-${local.account}-${var.region}"
  lifecycle { prevent_destroy = true }
}

resource "aws_s3_bucket_versioning" "logs" {
  bucket = aws_s3_bucket.logs.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "sse" {
  for_each = { evidence = aws_s3_bucket.evidence.id, logs = aws_s3_bucket.logs.id }
  bucket   = each.value
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}

resource "aws_s3_bucket_public_access_block" "pab" {
  for_each                = { evidence = aws_s3_bucket.evidence.id, logs = aws_s3_bucket.logs.id }
  bucket                  = each.value
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "own" {
  for_each = { evidence = aws_s3_bucket.evidence.id, logs = aws_s3_bucket.logs.id }
  bucket   = each.value
  rule { object_ownership = "BucketOwnerEnforced" }
}

data "aws_iam_policy_document" "evidence" {
  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.evidence.arn, "${aws_s3_bucket.evidence.arn}/*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
  statement {
    sid    = "G6LabRolesCannotAlterEvidence"
    effect = "Deny"
    actions = [
      "s3:DeleteObject", "s3:DeleteObjectVersion", "s3:BypassGovernanceRetention",
      "s3:PutObjectRetention", "s3:PutObjectLegalHold", "s3:PutBucketObjectLockConfiguration",
      "s3:PutBucketPolicy", "s3:DeleteBucketPolicy", "s3:PutBucketVersioning", "s3:PutLifecycleConfiguration",
    ]
    resources = [aws_s3_bucket.evidence.arn, "${aws_s3_bucket.evidence.arn}/*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "ArnLike"
      variable = "aws:PrincipalArn"
      values   = [local.lab_role_pattern]
    }
  }
}

resource "aws_s3_bucket_policy" "evidence" {
  bucket = aws_s3_bucket.evidence.id
  policy = data.aws_iam_policy_document.evidence.json
}

# Flow logs and resolver query logs are delivered by the log delivery service.
data "aws_iam_policy_document" "logs" {
  statement {
    sid       = "AWSLogDeliveryWrite"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.logs.arn}/*"]
    principals {
      type        = "Service"
      identifiers = ["delivery.logs.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account]
    }
  }
  statement {
    sid       = "AWSLogDeliveryAclCheck"
    actions   = ["s3:GetBucketAcl", "s3:ListBucket"]
    resources = [aws_s3_bucket.logs.arn]
    principals {
      type        = "Service"
      identifiers = ["delivery.logs.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account]
    }
  }
  dynamic "statement" {
    for_each = var.enable_cloudtrail ? [1] : []
    content {
      sid       = "CloudTrailAclCheck"
      actions   = ["s3:GetBucketAcl"]
      resources = [aws_s3_bucket.logs.arn]
      principals {
        type        = "Service"
        identifiers = ["cloudtrail.amazonaws.com"]
      }
    }
  }
  dynamic "statement" {
    for_each = var.enable_cloudtrail ? [1] : []
    content {
      sid       = "CloudTrailWrite"
      actions   = ["s3:PutObject"]
      resources = ["${aws_s3_bucket.logs.arn}/cloudtrail/AWSLogs/${local.account}/*"]
      principals {
        type        = "Service"
        identifiers = ["cloudtrail.amazonaws.com"]
      }
      condition {
        test     = "StringEquals"
        variable = "s3:x-amz-acl"
        values   = ["bucket-owner-full-control"]
      }
    }
  }
  statement {
    sid       = "LabRolesCannotDeleteLogs"
    effect    = "Deny"
    actions   = ["s3:DeleteObject", "s3:DeleteObjectVersion", "s3:PutBucketPolicy", "s3:PutLifecycleConfiguration"]
    resources = [aws_s3_bucket.logs.arn, "${aws_s3_bucket.logs.arn}/*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "ArnLike"
      variable = "aws:PrincipalArn"
      values   = [local.lab_role_pattern]
    }
  }
}

resource "aws_s3_bucket_policy" "logs" {
  bucket = aws_s3_bucket.logs.id
  policy = data.aws_iam_policy_document.logs.json
}

resource "aws_cloudtrail" "lab" {
  count                         = var.enable_cloudtrail ? 1 : 0
  name                          = "${local.prefix}-trail"
  s3_bucket_name                = aws_s3_bucket.logs.id
  s3_key_prefix                 = "cloudtrail"
  is_multi_region_trail         = true
  include_global_service_events = true
  enable_log_file_validation    = true
  # Write events only. The organization trail already holds the free first copy
  # of management events, so this second copy is billed; read events add volume
  # and nothing the lab's evidence needs.
  event_selector {
    read_write_type           = "WriteOnly"
    include_management_events = true
  }
  depends_on = [aws_s3_bucket_policy.logs]
}

# ---------------------------------------------------------------------------
# Permissions boundary on every lab role. It is a ceiling: lab roles exist to run
# workloads and tests, never to change the lab they run in.
# ---------------------------------------------------------------------------

data "aws_iam_policy_document" "boundary" {
  statement {
    sid       = "Ceiling"
    actions   = ["*"]
    resources = ["*"]
  }
  statement {
    sid    = "NoLabAlteration"
    effect = "Deny"
    actions = [
      "iam:*", "organizations:*", "account:*",
      "ec2:Create*", "ec2:Delete*", "ec2:Modify*", "ec2:Authorize*", "ec2:Revoke*",
      "ec2:Associate*", "ec2:Disassociate*", "ec2:Attach*", "ec2:Detach*", "ec2:Replace*",
      "ec2:RunInstances", "ec2:TerminateInstances", "ec2:AllocateAddress",
      "route53resolver:Create*", "route53resolver:Delete*", "route53resolver:Update*",
      "route53resolver:Associate*", "route53resolver:Disassociate*",
      "route53:Change*", "route53:Create*", "route53:Delete*",
      "cloudtrail:StopLogging", "cloudtrail:DeleteTrail", "cloudtrail:UpdateTrail", "cloudtrail:PutEventSelectors",
      "s3:BypassGovernanceRetention", "s3:PutBucketPolicy", "s3:DeleteBucketPolicy",
      "s3:PutBucketObjectLockConfiguration", "s3:DeleteBucket",
      "lambda:*", "scheduler:*", "events:Put*", "events:Delete*", "events:Disable*",
      "budgets:*", "ce:*", "sns:Delete*", "sns:Set*", "sns:Subscribe", "sns:Unsubscribe",
      "secretsmanager:GetSecretValue", "ssm:GetParameter*",
    ]
    resources = ["*"]
  }
  statement {
    sid       = "OnlyTheStopperSetsTheBrake"
    effect    = "Deny"
    actions   = ["ssm:PutParameter", "ssm:DeleteParameter", "ssm:DeleteParameters"]
    resources = ["*"]
    condition {
      test     = "ArnNotEquals"
      variable = "aws:PrincipalArn"
      values   = ["arn:${local.partition}:iam::${local.account}:role/${local.prefix}-stopper"]
    }
  }
  statement {
    sid         = "RegionPin"
    effect      = "Deny"
    not_actions = ["iam:*", "sts:*", "s3:*", "budgets:*", "ce:*", "cloudfront:*", "route53:*", "support:*"]
    resources   = ["*"]
    condition {
      test     = "StringNotEquals"
      variable = "aws:RequestedRegion"
      values   = [var.region]
    }
  }
}

resource "aws_iam_policy" "boundary" {
  name        = "${local.prefix}-boundary"
  description = "Ceiling on every role the TML lab creates (blueprint §3.2, layout B)"
  policy      = data.aws_iam_policy_document.boundary.json
}

data "aws_iam_policy_document" "ec2_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

# L-3: only what Session Manager needs. Not the AWS-managed instance policy,
# which also grants Parameter Store reads.
data "aws_iam_policy_document" "ssm_minimal" {
  statement {
    sid = "SessionManagerOnly"
    actions = [
      "ssm:UpdateInstanceInformation",
      "ssmmessages:CreateControlChannel", "ssmmessages:CreateDataChannel",
      "ssmmessages:OpenControlChannel", "ssmmessages:OpenDataChannel",
      "ec2messages:AcknowledgeMessage", "ec2messages:DeleteMessage", "ec2messages:FailMessage",
      "ec2messages:GetEndpoint", "ec2messages:GetMessages", "ec2messages:SendReply",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role" "host" {
  name                 = "${local.prefix}-host"
  assume_role_policy   = data.aws_iam_policy_document.ec2_trust.json
  permissions_boundary = aws_iam_policy.boundary.arn
}

resource "aws_iam_role_policy" "host" {
  name   = "session-manager-only"
  role   = aws_iam_role.host.id
  policy = data.aws_iam_policy_document.ssm_minimal.json
}

resource "aws_iam_instance_profile" "host" {
  name = "${local.prefix}-host"
  role = aws_iam_role.host.name
}

# The runner sits in Z2's position for the lab: drives tests on cell hosts through
# Run Command, writes results and evidence, reads logs, and evaluates the
# permission graph leg (L-4). It cannot delete evidence or change infrastructure.
data "aws_iam_policy_document" "runner" {
  source_policy_documents = [data.aws_iam_policy_document.ssm_minimal.json]
  statement {
    sid       = "WriteResultsAndEvidence"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.evidence.arn}/results/*", "${aws_s3_bucket.evidence.arn}/evidence/*"]
  }
  statement {
    sid       = "ReadLogsAndOwnEvidence"
    actions   = ["s3:GetObject", "s3:ListBucket"]
    resources = [aws_s3_bucket.logs.arn, "${aws_s3_bucket.logs.arn}/*", aws_s3_bucket.evidence.arn, "${aws_s3_bucket.evidence.arn}/*"]
  }
  statement {
    sid       = "DriveTestsOnCellHosts"
    actions   = ["ssm:SendCommand"]
    resources = ["arn:${local.partition}:ec2:${var.region}:${local.account}:instance/*"]
    condition {
      test     = "Null"
      variable = "ssm:resourceTag/tml:cell"
      values   = ["false"]
    }
  }
  statement {
    sid       = "DriveTestsDocument"
    actions   = ["ssm:SendCommand"]
    resources = ["arn:${local.partition}:ssm:${var.region}::document/AWS-RunShellScript"]
  }
  statement {
    sid       = "ReadCommandResults"
    actions   = ["ssm:GetCommandInvocation", "ssm:ListCommandInvocations", "ssm:ListCommands"]
    resources = ["*"]
  }
  statement {
    sid = "PermissionGraphLeg"
    actions = [
      "iam:SimulatePrincipalPolicy", "iam:GetRole", "iam:GetRolePolicy", "iam:ListRolePolicies",
      "iam:ListAttachedRolePolicies", "iam:GetPolicy", "iam:GetPolicyVersion", "iam:GetInstanceProfile",
    ]
    resources = ["*"]
  }
  statement {
    sid       = "Inventory"
    actions   = ["ec2:Describe*", "tag:GetResources", "route53resolver:List*", "route53resolver:Get*"]
    resources = ["*"]
  }
}

resource "aws_iam_role" "runner" {
  name                 = "${local.prefix}-runner"
  assume_role_policy   = data.aws_iam_policy_document.ec2_trust.json
  permissions_boundary = aws_iam_policy.boundary.arn
}

resource "aws_iam_role_policy" "runner" {
  name   = "runner"
  role   = aws_iam_role.runner.id
  policy = data.aws_iam_policy_document.runner.json
}

resource "aws_iam_instance_profile" "runner" {
  name = "${local.prefix}-runner"
  role = aws_iam_role.runner.name
}

# ---------------------------------------------------------------------------
# Alerts, brake flag, nightly stop, reaper (§3.4)
# ---------------------------------------------------------------------------

resource "aws_sns_topic" "alerts" {
  name = "${local.prefix}-alerts"
}

data "aws_iam_policy_document" "alerts" {
  statement {
    actions   = ["sns:Publish"]
    resources = [aws_sns_topic.alerts.arn]
    principals {
      type        = "Service"
      identifiers = ["events.amazonaws.com", "budgets.amazonaws.com", "costalerts.amazonaws.com"]
    }
  }
}

resource "aws_sns_topic_policy" "alerts" {
  arn    = aws_sns_topic.alerts.arn
  policy = data.aws_iam_policy_document.alerts.json
}

resource "aws_sns_topic_subscription" "alerts_email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

resource "aws_sns_topic" "brake" {
  name = "${local.prefix}-budget-brake"
}

data "aws_iam_policy_document" "brake_topic" {
  statement {
    actions   = ["sns:Publish"]
    resources = [aws_sns_topic.brake.arn]
    principals {
      type        = "Service"
      identifiers = ["budgets.amazonaws.com"]
    }
  }
}

resource "aws_sns_topic_policy" "brake" {
  arn    = aws_sns_topic.brake.arn
  policy = data.aws_iam_policy_document.brake_topic.json
}

resource "aws_ssm_parameter" "brake" {
  name        = "/tml/brake"
  type        = "String"
  value       = "off"
  description = "Budget brake. 'on' makes every cell refuse to apply. Set back to 'off' by hand after review."
  lifecycle { ignore_changes = [value] }
}

# Published for cells to read, so cells need no foundation state access.
resource "aws_ssm_parameter" "out" {
  for_each = {
    evidence_bucket = aws_s3_bucket.evidence.bucket
    logs_bucket     = aws_s3_bucket.logs.bucket
    host_profile    = aws_iam_instance_profile.host.name
    runner_profile  = aws_iam_instance_profile.runner.name
    host_role_arn   = aws_iam_role.host.arn
    runner_role_arn = aws_iam_role.runner.arn
    region          = var.region
  }
  name  = "/tml/foundation/${each.key}"
  type  = "String"
  value = each.value
}

data "archive_file" "stopper" {
  type        = "zip"
  source_file = "${path.module}/lambda/stopper.py"
  output_path = "${path.module}/lambda/stopper.zip"
}

data "aws_iam_policy_document" "lambda_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "stopper" {
  statement {
    actions   = ["ec2:DescribeInstances"]
    resources = ["*"]
  }
  statement {
    actions   = ["ec2:StopInstances"]
    resources = ["arn:${local.partition}:ec2:${var.region}:${local.account}:instance/*"]
    condition {
      test     = "Null"
      variable = "aws:ResourceTag/tml:cell"
      values   = ["false"]
    }
  }
  statement {
    actions   = ["ssm:PutParameter"]
    resources = [aws_ssm_parameter.brake.arn]
  }
  statement {
    actions   = ["sns:Publish"]
    resources = [aws_sns_topic.alerts.arn]
  }
  statement {
    actions   = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["arn:${local.partition}:logs:${var.region}:${local.account}:*"]
  }
}

resource "aws_iam_role" "stopper" {
  name                 = "${local.prefix}-stopper"
  assume_role_policy   = data.aws_iam_policy_document.lambda_trust.json
  permissions_boundary = aws_iam_policy.boundary.arn
}

resource "aws_iam_role_policy" "stopper" {
  name   = "stopper"
  role   = aws_iam_role.stopper.id
  policy = data.aws_iam_policy_document.stopper.json
}

resource "aws_lambda_function" "stopper" {
  function_name    = "${local.prefix}-stopper"
  role             = aws_iam_role.stopper.arn
  runtime          = "python3.12"
  handler          = "stopper.handler"
  filename         = data.archive_file.stopper.output_path
  source_code_hash = data.archive_file.stopper.output_base64sha256
  timeout          = 120
  environment {
    variables = {
      ALERT_TOPIC_ARN = aws_sns_topic.alerts.arn
      BRAKE_PARAMETER = aws_ssm_parameter.brake.name
    }
  }
}

resource "aws_sns_topic_subscription" "brake_lambda" {
  topic_arn = aws_sns_topic.brake.arn
  protocol  = "lambda"
  endpoint  = aws_lambda_function.stopper.arn
}

resource "aws_lambda_permission" "brake" {
  statement_id  = "budget-brake"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.stopper.function_name
  principal     = "sns.amazonaws.com"
  source_arn    = aws_sns_topic.brake.arn
}

data "aws_iam_policy_document" "scheduler_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["scheduler.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "scheduler" {
  name                 = "${local.prefix}-scheduler"
  assume_role_policy   = data.aws_iam_policy_document.scheduler_trust.json
  permissions_boundary = aws_iam_policy.boundary.arn
}

resource "aws_iam_role_policy" "scheduler" {
  name = "invoke-stopper"
  role = aws_iam_role.scheduler.id
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Action = "lambda:InvokeFunction", Resource = aws_lambda_function.stopper.arn }]
  })
}

resource "aws_scheduler_schedule" "nightly" {
  name                         = "${local.prefix}-nightly-stop"
  schedule_expression          = var.nightly_stop_cron
  schedule_expression_timezone = var.timezone
  flexible_time_window { mode = "OFF" }
  target {
    arn      = aws_lambda_function.stopper.arn
    role_arn = aws_iam_role.scheduler.arn
    input    = jsonencode({ mode = "nightly" })
  }
}

resource "aws_scheduler_schedule" "reaper" {
  name                = "${local.prefix}-reaper"
  schedule_expression = var.reaper_rate
  flexible_time_window { mode = "OFF" }
  target {
    arn      = aws_lambda_function.stopper.arn
    role_arn = aws_iam_role.scheduler.arn
    input    = jsonencode({ mode = "reaper" })
  }
}

# ---------------------------------------------------------------------------
# Budget (§3.4). Created only when budget_monthly_usd is set, because budgets may
# need billing permissions held by the employer's cloud team.
#
# Budget actions can stop EC2 instances only by fixed instance ID, and cells are
# rebuilt with new IDs every session, so the brake is the top threshold's SNS
# notification invoking the stopper instead.
# ---------------------------------------------------------------------------

# Scope. The lab account also holds infrastructure that is not the lab. An
# unfiltered budget counts all of it, so a brake on an unfiltered budget would
# stop the lab because of someone else's spend. The brake therefore exists only
# when the budget is filtered to the tml:owner tag, which needs that tag active
# as a cost allocation tag (activated from the organization's management
# account). Until then the budget is account-wide and only sends email.

resource "aws_budgets_budget" "lab" {
  count        = var.budget_monthly_usd == null ? 0 : 1
  name         = "${local.prefix}-monthly"
  budget_type  = "COST"
  limit_amount = tostring(var.budget_monthly_usd)
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  dynamic "cost_filter" {
    for_each = var.cost_allocation_tag_active ? [1] : []
    content {
      name   = "TagKeyValue"
      values = ["user:tml:owner$${var.owner}"]
    }
  }

  dynamic "notification" {
    for_each = var.budget_alert_percentages
    content {
      comparison_operator        = "GREATER_THAN"
      threshold                  = notification.value
      threshold_type             = "PERCENTAGE"
      notification_type          = "ACTUAL"
      subscriber_email_addresses = [var.alert_email]
    }
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_email_addresses = [var.alert_email]
  }

  dynamic "notification" {
    for_each = var.cost_allocation_tag_active ? [1] : []
    content {
      comparison_operator       = "GREATER_THAN"
      threshold                 = var.budget_brake_percentage
      threshold_type            = "PERCENTAGE"
      notification_type         = "ACTUAL"
      subscriber_sns_topic_arns = [aws_sns_topic.brake.arn]
    }
  }
}

resource "aws_ce_anomaly_monitor" "lab" {
  count             = var.anomaly_alert_usd == null ? 0 : 1
  name              = var.cost_allocation_tag_active ? "${local.prefix}-tagged" : "${local.prefix}-services"
  monitor_type      = var.cost_allocation_tag_active ? "CUSTOM" : "DIMENSIONAL"
  monitor_dimension = var.cost_allocation_tag_active ? null : "SERVICE"
  # Untagged: every service in the account, lab or not. Tagged: lab spend only.
  monitor_specification = var.cost_allocation_tag_active ? jsonencode({
    Tags = { Key = "tml:owner", Values = [var.owner], MatchOptions = ["EQUALS"] }
  }) : null
}

resource "aws_ce_anomaly_subscription" "lab" {
  count            = var.anomaly_alert_usd == null ? 0 : 1
  name             = "${local.prefix}-anomalies"
  frequency        = "IMMEDIATE"
  monitor_arn_list = [aws_ce_anomaly_monitor.lab[0].arn]
  subscriber {
    type    = "SNS"
    address = aws_sns_topic.alerts.arn
  }
  threshold_expression {
    dimension {
      key           = "ANOMALY_TOTAL_IMPACT_ABSOLUTE"
      match_options = ["GREATER_THAN_OR_EQUAL"]
      values        = [tostring(var.anomaly_alert_usd)]
    }
  }
}

# ---------------------------------------------------------------------------
# Detective guardrails. Preventive denies cannot be placed on the operator's own
# role in this account, so the forbidden calls alert instead. These rules match
# management events EventBridge receives through CloudTrail; confirm in the first
# session that an organization or account trail is delivering them (probe output
# cloudtrail.describe), or enable_cloudtrail.
# ---------------------------------------------------------------------------

resource "aws_cloudwatch_event_rule" "forbidden" {
  name        = "${local.prefix}-forbidden-calls"
  description = "G-2/G-3/G-4 detective: internet paths, metadata v1, GPU launches"
  event_pattern = jsonencode({
    source        = ["aws.ec2"]
    "detail-type" = ["AWS API Call via CloudTrail"]
    detail = {
      eventName = ["CreateInternetGateway", "AttachInternetGateway", "CreateNatGateway",
      "CreateEgressOnlyInternetGateway", "AllocateAddress", "CreateTransitGateway"]
    }
  })
}

resource "aws_cloudwatch_event_rule" "imdsv1" {
  name        = "${local.prefix}-imdsv1-launch"
  description = "G-4 detective: an instance launched or modified with metadata v1 allowed"
  event_pattern = jsonencode({
    source        = ["aws.ec2"]
    "detail-type" = ["AWS API Call via CloudTrail"]
    detail = {
      eventName = ["RunInstances", "ModifyInstanceMetadataOptions"]
      requestParameters = {
        "$or" = [
          { metadataOptions = { httpTokens = ["optional"] } },
          { httpTokens = ["optional"] },
        ]
      }
    }
  })
}

resource "aws_cloudwatch_event_target" "forbidden" {
  for_each = { forbidden = aws_cloudwatch_event_rule.forbidden.name, imdsv1 = aws_cloudwatch_event_rule.imdsv1.name }
  rule     = each.value
  arn      = aws_sns_topic.alerts.arn
}
