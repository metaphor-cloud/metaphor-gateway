output "vpc_id" {
  description = "VPC this example created."
  value       = aws_vpc.this.id
}

output "private_subnet_ids" {
  description = "Launch workloads here."
  value       = aws_subnet.private[*].id
}

output "autoscaling_group_name" {
  description = "Auto Scaling group that holds the gateways."
  value       = module.gateway.autoscaling_group_name
}

output "target_group_arn" {
  description = "Target group whose health is the fleet's health."
  value       = module.gateway.target_group_arn
}

output "test_workload_ids" {
  description = "Test workload instances, when create_test_workload is on."
  value       = aws_instance.workload[*].id
}

output "test_commands" {
  description = "Each prints one workload's egress address: an Elastic IP tagged with this stack, in that workload's zone."
  value       = [for i in aws_instance.workload : "aws ssm start-session --target ${i.id} --document-name AWS-StartInteractiveCommand --parameters command='curl -s https://checkip.amazonaws.com'"]
}
