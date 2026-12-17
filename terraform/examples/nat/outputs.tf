output "egress_ip" {
  description = "Address the private subnet's traffic leaves from."
  value       = module.gateway.public_ip
}

output "vpc_id" {
  description = "VPC this example created."
  value       = aws_vpc.this.id
}

output "private_subnet_id" {
  description = "Launch workloads here."
  value       = aws_subnet.private.id
}

output "test_workload_id" {
  description = "Test workload instance, when create_test_workload is on."
  value       = one(aws_instance.workload[*].id)
}

output "test_command" {
  description = "Prints the workload's egress address, which must equal egress_ip."
  value       = var.create_test_workload ? "aws ssm start-session --target ${aws_instance.workload[0].id} --document-name AWS-StartInteractiveCommand --parameters command='curl -s https://checkip.amazonaws.com'" : null
}
