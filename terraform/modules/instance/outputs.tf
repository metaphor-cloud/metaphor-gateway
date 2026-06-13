output "instance_id" {
  description = "ID of the NAT instance."
  value       = aws_instance.this.id
}

output "primary_network_interface_id" {
  description = "Primary ENI of the NAT instance (target of the private default routes)."
  value       = aws_instance.this.primary_network_interface_id
}

output "private_ip" {
  description = "Private IP of the NAT instance."
  value       = aws_instance.this.private_ip
}

output "public_ip" {
  description = "Public egress IP: the created or supplied Elastic IP, otherwise the subnet's auto-assigned public IP (may be empty if the subnet does not auto-assign)."
  value = local.use_existing_eip ? data.aws_eip.existing[0].public_ip : (
    var.create_eip ? aws_eip.this[0].public_ip : aws_instance.this.public_ip
  )
}
