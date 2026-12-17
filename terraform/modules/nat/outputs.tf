output "stack_id" {
  description = "CloudFormation stack that holds the gateway."
  value       = aws_cloudformation_stack.gateway.id
}

output "public_ip" {
  description = "Elastic IP that workloads egress from."
  value       = aws_cloudformation_stack.gateway.outputs["NATInstancePublicIp"]
}

output "autoscaling_group_name" {
  description = "Auto Scaling group of one that holds the gateway instance."
  value       = aws_cloudformation_stack.gateway.outputs["AutoScalingGroupName"]
}

output "egress_network_interface_id" {
  description = "Persistent network interface the private route tables point at."
  value       = aws_cloudformation_stack.gateway.outputs["EgressNetworkInterfaceId"]
}

output "egress_private_ip" {
  description = "Private address of the egress interface. Allow it in workload security groups when enable_warp_ingress_snat is on."
  value       = aws_cloudformation_stack.gateway.outputs["EgressPrivateIp"]
}

output "gateway_version" {
  description = "Version or channel the gateway resolves its AMI from."
  value       = aws_cloudformation_stack.gateway.outputs["GatewayVersionResolved"]
}

output "stack_outputs" {
  description = "Every output of the stack, including the commands for finding the current instance and running an update check."
  value       = aws_cloudformation_stack.gateway.outputs
}
