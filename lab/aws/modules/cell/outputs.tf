output "vpc_id" { value = aws_vpc.this.id }
output "subnet_ids" { value = { for k, s in aws_subnet.this : k => s.id } }
output "security_group_ids" { value = { for k, g in aws_security_group.zone : k => g.id } }
output "lab_zone_id" { value = aws_route53_zone.lab.zone_id }
output "lab_zone_name" { value = var.lab_zone_name }
output "sink_ip" { value = module.sink.private_ip }
output "sink_instance_id" { value = module.sink.instance_id }
output "runner_instance_id" { value = module.runner.instance_id }
output "base_tags" {
  value = local.base_tags
}
output "active_flows" {
  description = "Flows open in this arm, keyed from-to-protocol-ports, with control = true where the flow exists in one arm only."
  value       = { for k, f in local.active_flows : k => f.control }
}
