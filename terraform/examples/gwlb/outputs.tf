output "gwlb_arn" {
  description = "ARN of the Gateway Load Balancer."
  value       = module.gateway.gwlb_arn
}

output "endpoint_service_name" {
  description = "GWLB endpoint service name."
  value       = module.gateway.endpoint_service_name
}

output "target_group_arn" {
  description = "GENEVE target group ARN."
  value       = module.gateway.target_group_arn
}

output "asg_name" {
  description = "Auto Scaling group managing the NAT instances."
  value       = module.gateway.asg_name
}

output "endpoint_ids" {
  description = "GWLB endpoint IDs, one per AZ."
  value       = module.gateway.endpoint_ids
}
