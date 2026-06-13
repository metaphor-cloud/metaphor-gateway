variable "region" {
  description = "AWS region to deploy into."
  type        = string
}

variable "name" {
  description = "Name prefix for all resources. The AZ key is appended per instance."
  type        = string
  default     = "metaphor-nat"
}

variable "vpc_id" {
  description = "VPC where the NAT instances are deployed."
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block of the VPC."
  type        = string
}

variable "availability_zones" {
  description = "One entry per AZ: the public subnet for that AZ's NAT instance and the private route table to route through it."
  type = map(object({
    public_subnet_id       = string
    private_route_table_id = string
  }))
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
