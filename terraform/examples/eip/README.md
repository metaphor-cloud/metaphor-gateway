# Example: Elastic IP options

The same single NAT instance as `../single-instance`, demonstrating both
Elastic IP styles of the `instance` module:

1. Create a new EIP (the default, `create_eip = true`). Terraform owns the
   allocation; destroying the stack releases the IP.
2. Bring an existing allocation by setting `eip_allocation_id`. The module
   only associates it, so the IP outlives the stack. Use this when the
   egress IP is allowlisted by downstream services.

`eip_allocation_id` takes precedence over `create_eip`.

```sh
cp terraform.tfvars.example terraform.tfvars
# edit terraform.tfvars (optionally uncomment eip_allocation_id)
terraform init
terraform apply
```
