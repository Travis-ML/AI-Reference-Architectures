output "evidence_bucket" { value = aws_s3_bucket.evidence.bucket }
output "logs_bucket" { value = aws_s3_bucket.logs.bucket }
output "host_instance_profile" { value = aws_iam_instance_profile.host.name }
output "runner_instance_profile" { value = aws_iam_instance_profile.runner.name }
output "boundary_policy_arn" { value = aws_iam_policy.boundary.arn }
output "alerts_topic_arn" { value = aws_sns_topic.alerts.arn }
