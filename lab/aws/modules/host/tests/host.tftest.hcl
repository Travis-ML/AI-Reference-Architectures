mock_provider "aws" {}

variables {
  cell              = "test"
  arm               = "defended"
  name              = "z1-app"
  zone              = "z1"
  subnet_id         = "subnet-0"
  security_group_id = "sg-0"
  instance_profile  = "tml-lab-host"
  ami_id            = "ami-0123456789abcdef0"
  instance_type     = "m7i.large"
}

run "defended_defaults" {
  command = plan
  assert {
    condition     = aws_instance.this.metadata_options[0].http_tokens == "required" && aws_instance.this.metadata_options[0].http_put_response_hop_limit == 1
    error_message = "L-1: metadata v2 only, hop limit 1."
  }
  assert {
    condition     = strcontains(aws_instance.this.user_data, "meta skuid != 0")
    error_message = "L-2: metadata restricted to root."
  }
  assert {
    condition     = aws_instance.this.associate_public_ip_address == false
    error_message = "No public IP."
  }
  assert {
    condition     = aws_instance.this.tags["tml:control"] == "false"
    error_message = "A default host is not a control."
  }
}

run "metadata_v1_is_a_tagged_control" {
  command = plan
  variables { metadata_v1_allowed = true }
  assert {
    condition     = aws_instance.this.metadata_options[0].http_tokens == "optional" && aws_instance.this.tags["tml:control"] == "true"
    error_message = "Metadata v1 appears only as a tagged control."
  }
}

run "nested_virtualization" {
  command = plan
  variables {
    nested_virtualization = true
    instance_type         = "c8i.large"
  }
  assert {
    condition     = aws_instance.this.cpu_options[0].nested_virtualization == "enabled"
    error_message = "Nested virtualization enabled at launch."
  }
}

run "burstable_refused" {
  command = plan
  variables { instance_type = "t3.large" }
  expect_failures = [aws_instance.this]
}

run "gpu_refused" {
  command = plan
  variables { instance_type = "g6.xlarge" }
  expect_failures = [aws_instance.this]
}
