# Offline checks of the cell module's refusals, with a mocked AWS provider.

mock_provider "aws" {
  override_data {
    target = data.aws_caller_identity.me
    values = { account_id = "000000000000" }
  }
  override_data {
    target = data.aws_region.current
    values = { region = "us-east-1" }
  }
  override_data {
    target = data.aws_iam_policy_document.interface_endpoint
    values = { json = "{}" }
  }
  override_data {
    target = data.aws_iam_policy_document.s3_endpoint
    values = { json = "{}" }
  }
}

variables {
  cell                    = "test"
  arm                     = "defended"
  build_record            = "BR-TEST-0"
  expires                 = "2099-01-01T00:00:00Z"
  brake                   = "off"
  availability_zone       = "us-east-1a"
  ami_id                  = "ami-0123456789abcdef0"
  instance_type           = "m7i.large"
  host_instance_profile   = "tml-lab-host"
  runner_instance_profile = "tml-lab-runner"
  evidence_bucket         = "tml-lab-evidence-test"
  logs_bucket             = "tml-lab-logs-test"
  flows                   = []
}

run "plans_when_clear" {
  command = plan
  assert {
    condition     = length(aws_route_table.this) == 7
    error_message = "One route table per subnet."
  }
  assert {
    condition     = length(aws_vpc_endpoint.s3.route_table_ids) == 1
    error_message = "The S3 gateway endpoint is on the runner route table only (L-8)."
  }
  assert {
    condition     = aws_route53_resolver_firewall_rule.sink.block_override_domain == "sink.lab.internal."
    error_message = "Every name outside the allowlist is answered with the sink (L-5)."
  }
}

run "brake_on_refuses" {
  command = plan
  variables { brake = "on" }
  expect_failures = [terraform_data.guard]
}

run "expired_session_refuses" {
  command = plan
  variables { expires = "2000-01-01T00:00:00Z" }
  expect_failures = [terraform_data.guard]
}

run "bad_arm_refuses" {
  command = plan
  variables { arm = "half-defended" }
  expect_failures = [terraform_data.guard]
}

run "flow_from_sink_refused" {
  command = plan
  variables {
    flows = [{ from = "sink", to = "z1", protocol = "tcp", from_port = 1, to_port = 1, arms = ["defended"], description = "x" }]
  }
  expect_failures = [var.flows]
}

run "flow_to_runner_refused" {
  command = plan
  variables {
    flows = [{ from = "z1", to = "runner", protocol = "tcp", from_port = 1, to_port = 1, arms = ["defended"], description = "x" }]
  }
  expect_failures = [var.flows]
}
