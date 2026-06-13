output "instance_ids" {
  description = "NAT instance ID per AZ."
  value       = { for az, m in module.nat : az => m.instance_id }
}

output "public_ips" {
  description = "Public egress IP per AZ."
  value       = { for az, m in module.nat : az => m.public_ip }
}
