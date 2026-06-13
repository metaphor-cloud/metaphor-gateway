variable "region" {
  description = "AWS region to deploy into."
  type        = string
}

variable "name" {
  description = "Name prefix for all resources."
  type        = string
  default     = "metaphor-nat"
}

variable "vpc_id" {
  description = "VPC where the NAT instance is deployed."
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block of the VPC."
  type        = string
}

variable "public_subnet_id" {
  description = "Public subnet for the NAT instance."
  type        = string
}

variable "private_route_table_ids" {
  description = "Private route tables that should default-route through the NAT instance."
  type        = list(string)
}

variable "eip_allocation_id" {
  description = "Existing Elastic IP allocation ID to associate (leave null to create a new EIP)."
  type        = string
  default     = null
}
