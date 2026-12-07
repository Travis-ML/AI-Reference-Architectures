variable "region" { type = string }
variable "arm" {
  type        = string
  description = "defended or undefended. One state per cell: switching arms replaces the cell (§8.3 step 7)."
}
variable "build_record" {
  type        = string
  description = "e.g. BR-RA03-0.1. Written before the first apply (§8.3 step 1)."
}
variable "expires" {
  type        = string
  description = "RFC 3339 end of this session, e.g. 2026-12-05T23:00:00Z. The reaper stops every host whose tml:expires has passed, so a past value stops the cell within the hour."
  validation {
    condition     = can(timecmp(var.expires, plantimestamp())) && timecmp(var.expires, plantimestamp()) > 0
    error_message = "expires must be an RFC 3339 time in the future; a past value gets the cell stopped by the reaper."
  }
}
variable "availability_zone" { type = string }
variable "vpc_cidr" {
  type    = string
  default = "10.60.0.0/16"
}
variable "ami_id" {
  type        = string
  description = "Baked AMI for the build record. null uses the stock AL2023 image, which is acceptable for stage 1 preflight only."
  default     = null
}
variable "instance_type" {
  type        = string
  description = "One fixed, non-burstable type for every host, recorded in the build record."
  default     = "m7i.large"
}
variable "enable_z0" {
  type        = bool
  description = "The Z0 host carries the adversarial harness, which is gated on RA-11's structural tier."
  default     = false
}
variable "lab_secrets" {
  type        = map(string)
  description = "Lab-only secrets (SPICEDB_KEY, SOURCE_SA_TOKEN, SOURCE_INDEXER_TOKEN). Generated into secrets.auto.tfvars by lab/ra03/aws-secrets.sh; gitignored. Unused until a baked AMI is set."
  sensitive   = true
  default = {
    SPICEDB_KEY          = "unset"
    SOURCE_SA_TOKEN      = "unset"
    SOURCE_INDEXER_TOKEN = "unset"
  }
}
