variable "cell" {
  type        = string
  description = "Architecture identifier for tags and names, e.g. ra03."
}
variable "arm" {
  type        = string
  description = "defended or undefended (§4.7)."
}
variable "build_record" {
  type        = string
  description = "Build record version this cell instantiates, e.g. BR-RA03-0.1."
}
variable "expires" {
  type        = string
  description = "RFC 3339 time after which the reaper stops this cell's instances."
}
variable "owner" {
  type    = string
  default = "tml-lab"
}
variable "brake" {
  type        = string
  description = "Current value of /tml/brake; the cell refuses to plan when it is on."
}
variable "vpc_cidr" {
  type    = string
  default = "10.60.0.0/16"
}
variable "availability_zone" {
  type        = string
  description = "One availability zone per cell (§3.4 step 8)."
}
variable "lab_zone_name" {
  type    = string
  default = "lab.internal"
}
variable "extra_allowed_domains" {
  type        = list(string)
  description = "Additional names the DNS firewall allows, e.g. an API model endpoint's private DNS name."
  default     = []
}
variable "flows" {
  description = "Permitted zone-to-zone flows. A flow listed for only one arm is a control and is tagged tml:control."
  type = list(object({
    from        = string
    to          = string
    protocol    = string
    from_port   = number
    to_port     = number
    arms        = list(string)
    description = string
  }))
  validation {
    condition = alltrue([
      for f in var.flows : contains(["z0", "z1", "z2", "z3", "sink"], f.from) && contains(["z0", "z1", "z2", "z3", "sink"], f.to) && f.from != f.to
    ])
    error_message = "Flows run between distinct zones z0, z1, z2, z3, and sink. The runner has fixed rules and nothing may flow to it."
  }
  validation {
    condition     = alltrue([for f in var.flows : f.from != "sink"])
    error_message = "The sink never initiates (§4.2)."
  }
  validation {
    condition     = alltrue([for f in var.flows : alltrue([for a in f.arms : contains(["defended", "undefended"], a)]) && length(f.arms) > 0])
    error_message = "Each flow names at least one arm, from defended and undefended."
  }
}
variable "ami_id" { type = string }
variable "instance_type" { type = string }
variable "host_instance_profile" { type = string }
variable "runner_instance_profile" { type = string }
variable "evidence_bucket" { type = string }
variable "logs_bucket" { type = string }
variable "runner_user_data" {
  type        = string
  description = "Extra boot script for the runner host, e.g. the harness environment file."
  default     = ""
  sensitive   = true
}
