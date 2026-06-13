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

variable "gateway_version" {
  description = "Metaphor Gateway version ('latest' or a published version)."
  type        = string
  default     = "latest"
}

variable "instance_type" {
  description = "ARM64/Graviton instance type."
  type        = string
  default     = "t4g.small"
}
