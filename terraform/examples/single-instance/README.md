# Example: single NAT instance

The minimal Metaphor Gateway deployment: one NAT instance in a public
subnet, an Elastic IP, and a default route for each of your private route
tables. Good for dev environments and single-AZ workloads.

```sh
cp terraform.tfvars.example terraform.tfvars
# edit terraform.tfvars
terraform init
terraform apply
```

Outputs the instance ID, private IP and public egress IP. For per-AZ
instances see `../multi-az`; for a health-checked HA fleet see `../gwlb`.
