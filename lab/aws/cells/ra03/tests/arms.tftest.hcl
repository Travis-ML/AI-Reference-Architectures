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
    condition     = toset([for k, c in module.cell.active_flows : k if c]) == toset(["z2-z3-tcp-8090-8090", "z2-z1-tcp-6333-6333"])
    error_message = "Defended-only flows are the scoped indexer's, and they are tagged as controls."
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
    condition     = toset([for k, c in module.cell.active_flows : k if c]) == toset(["z1-z3-tcp-8090-8090"])
    error_message = "The only undefended-only flow in RA-03 is Z1 to Z3 (the crawler)."
  }
}

run "baked_ami_starts_zone_services" {
  command = plan
  variables {
    arm    = "defended"
    ami_id = "ami-0fedcba9876543210"
    lab_secrets = {
      SPICEDB_KEY          = "k1"
      SOURCE_SA_TOKEN      = "k2"
      SOURCE_INDEXER_TOKEN = "k3"
    }
  }
  assert {
    condition     = !strcontains(local.compose_up["z1"], "SOURCE_SA_TOKEN")
    error_message = "Defended Z1 receives no source service account token."
  }
  assert {
    condition     = strcontains(local.compose_up["z3"], "SOURCE_SA_TOKEN=k2")
    error_message = "Z3 holds the source secrets."
  }
}

run "undefended_z1_holds_the_token" {
  command = plan
  variables {
    arm    = "undefended"
    ami_id = "ami-0fedcba9876543210"
    lab_secrets = {
      SPICEDB_KEY          = "k1"
      SOURCE_SA_TOKEN      = "k2"
      SOURCE_INDEXER_TOKEN = "k3"
    }
  }
  assert {
    condition     = strcontains(local.compose_up["z1"], "SOURCE_SA_TOKEN=k2") && !strcontains(local.compose_up["z1"], "SPICEDB_KEY")
    error_message = "Undefended Z1 holds exactly the service account token."
  }
  assert {
    condition     = module.host["z1"].tags["tml:control"] == "true" && module.host["z2"].tags["tml:control"] == "false"
    error_message = "On the baked AMI, Z1 (whose secrets differ by arm) is a declared control and Z2 is not."
  }
}

run "past_expiry_is_refused" {
  command = plan
  variables {
    arm     = "defended"
    expires = "2020-01-01T00:00:00Z"
  }
  expect_failures = [var.expires]
}
