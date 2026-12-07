variable "cell" { type = string }
variable "arm" { type = string }
variable "name" {
  type        = string
  description = "Host role within the cell, e.g. z1-app, sink, runner."
}
variable "zone" {
  type        = string
  description = "z0, z1, z2, z3, sink, or runner."
}
variable "subnet_id" { type = string }
variable "security_group_id" { type = string }
variable "instance_profile" { type = string }
variable "ami_id" { type = string }
variable "instance_type" { type = string }
variable "root_volume_gb" {
  type    = number
  default = 30
}
variable "nested_virtualization" {
  type    = bool
  default = false
}
variable "metadata_v1_allowed" {
  type        = bool
  description = "Only an undefended arm that the architecture's §5 definition calls for sets this. Tags the host tml:control."
  default     = false
}
variable "restrict_metadata_to_root" {
  type        = bool
  description = "L-2. Turned off only by an undefended arm definition. Tags the host tml:control."
  default     = true
}
variable "control" {
  type        = bool
  description = "The cell declares this host's configuration differs between arms as a control (for example, a credential only one arm holds). Tags the host tml:control."
  default     = false
}
variable "user_data_extra" {
  type    = string
  default = ""
}
variable "tags" {
  type    = map(string)
  default = {}
}
