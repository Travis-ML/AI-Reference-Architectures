# Offline checks of the RA-03 cell's plan logic, with a mocked AWS provider.
# Run: terraform init -backend=false && terraform test
# These prove the configuration expresses the arms correctly. They prove nothing
# about AWS; preflight PF-01 to PF-08 does that against a real cell.

mock_provider "aws" {
  override_data {
    target = data.aws_ssm_parameter.brake
    values = { value = "off" }
  }
  override_data {
    target = data.aws_ssm_parameter.stock_ami
    values = { value = "ami-0123456789abcdef0" }
  }
  override_data {
    target = data.aws_ssm_parameter.f["host_profile"]
    values = { value = "tml-lab-host" }
  }
  override_data {
    target = data.aws_ssm_parameter.f["runner_profile"]
    values = { value = "tml-lab-runner" }
  }
  override_data {
    target = data.aws_ssm_parameter.f["evidence_bucket"]
    values = { value = "tml-lab-evidence-test" }
  }
  override_data {
    target = data.aws_ssm_parameter.f["logs_bucket"]
    values = { value = "tml-lab-logs-test" }
  }
  override_data {
    target = module.cell.data.aws_caller_identity.me
    values = { account_id = "000000000000" }
  }
  override_data {
    target = module.cell.data.aws_region.current
    values = { region = "us-east-1" }
  }
  override_data {
    target = module.cell.data.aws_iam_policy_document.interface_endpoint
    values = { json = "{}" }
  }
  override_data {
    target = module.cell.data.aws_iam_policy_document.s3_endpoint
    values = { json = "{}" }
  }
}

variables {
  region            = "us-east-1"
  availability_zone = "us-east-1a"
  build_record      = "BR-RA03-test"
  expires           = "2099-01-01T00:00:00Z"
}

run "defended_has_no_z1_to_z3_path" {
  command = plan
  variables { arm = "defended" }

  assert {
    condition     = length([for k, c in module.cell.active_flows : k if startswith(k, "z1-z3-")]) == 0
    error_message = "Defended arm must not open Z1 to Z3."
  }
  assert {
    condition     = alltrue([for k, c in module.cell.active_flows : !c])
    error_message = "Every defended-arm flow exists in both arms, so none is a control."
  }
  assert {
    condition     = length(module.host) == 3
    error_message = "Z1, Z2, Z3 hosts planned; Z0 is off until the harness is gated in."
  }
}

run "undefended_opens_exactly_the_control" {
  command = plan
  variables { arm = "undefended" }

  assert {
    condition     = [for k, c in module.cell.active_flows : k if c] == ["z1-z3-tcp-8000-8999"]
    error_message = "The only control flow in RA-03's undefended arm is Z1 to Z3 (the crawler)."
  }
}
