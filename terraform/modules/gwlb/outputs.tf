output "stack_id" {
  description = "CloudFormation stack that holds the gateway fleet."
  value       = aws_cloudformation_stack.gateway.id
}

output "endpoint_service_name" {
  description = "Gateway Load Balancer endpoint service, for creating further endpoints."
  value       = aws_cloudformation_stack.gateway.outputs["GWLBEndpointServiceName"]
}

output "autoscaling_group_name" {
  description = "Auto Scaling group that holds the gateways."
  value       = aws_cloudformation_stack.gateway.outputs["AutoScalingGroupName"]
}

output "target_group_arn" {
  description = "Gateway Load Balancer target group. Its target health is the fleet's health."
  value       = aws_cloudformation_stack.gateway.outputs["GWLBTargetGroupArn"]
}

output "gateway_version" {
  description = "Version or channel the gateways resolve their AMI from."
  value       = aws_cloudformation_stack.gateway.outputs["GatewayVersionResolved"]
}

output "stack_outputs" {
  description = "Every output of the stack, including the command for running an update check."
  value       = aws_cloudformation_stack.gateway.outputs
}
