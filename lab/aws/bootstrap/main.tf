# Creates the S3 bucket that holds Terraform state for foundation/ and every cell.
# Applied once, with local state. Keep the local terraform.tfstate from this root
# somewhere safe, or import the bucket later; it is the only local state in the lab.

terraform {
  required_version = ">= 1.11"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.70" }
  }
}

variable "region" {
  type        = string
  description = "The single lab region (G-1)."
}

provider "aws" {
  region = var.region
  default_tags {
    tags = { "tml:cell" = "foundation", "tml:owner" = "tml-lab", "tml:component" = "tfstate" }
  }
}

data "aws_caller_identity" "me" {}

resource "aws_s3_bucket" "state" {
  bucket = "tml-lab-tfstate-${data.aws_caller_identity.me.account_id}-${var.region}"
  lifecycle { prevent_destroy = true }
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "state" {
  bucket = aws_s3_bucket.state.id
  rule { object_ownership = "BucketOwnerEnforced" }
}

output "state_bucket" {
  value = aws_s3_bucket.state.bucket
}

output "backend_hcl" {
  description = "Write this to backend.hcl in foundation/ and each cell, changing key per root."
  value       = <<-EOT
    bucket       = "${aws_s3_bucket.state.bucket}"
    region       = "${var.region}"
    use_lockfile = true
    encrypt      = true
    key          = "<root>/terraform.tfstate"
  EOT
}
