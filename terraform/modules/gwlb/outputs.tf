output "gwlb_arn" {
  description = "ARN of the Gateway Load Balancer."
  value       = aws_lb.this.arn
}

output "endpoint_service_name" {
  description = "GWLB endpoint service name (for creating additional endpoints)."
  value       = aws_vpc_endpoint_service.this.service_name
}

output "target_group_arn" {
  description = "GENEVE target group ARN (for monitoring target health)."
  value       = aws_lb_target_group.this.arn
}

output "asg_name" {
  description = "Auto Scaling group managing the NAT instances."
  value       = aws_autoscaling_group.this.name
}

output "endpoint_ids" {
  description = "GWLB endpoint IDs, one per endpoint subnet (in input order)."
  value       = aws_vpc_endpoint.gwlb[*].id
}
