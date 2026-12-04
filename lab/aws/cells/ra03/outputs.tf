output "vpc_id" { value = module.cell.vpc_id }
output "runner_instance_id" { value = module.cell.runner_instance_id }
output "sink_instance_id" { value = module.cell.sink_instance_id }
output "host_instance_ids" { value = { for k, h in module.host : k => h.instance_id } }
output "ami_id" { value = local.ami_id }
