output "instance_id" {
  description = "ID of the NAT instance."
  value       = module.nat.instance_id
}

output "public_ip" {
  description = "Public egress IP of the NAT instance."
  value       = module.nat.public_ip
}
