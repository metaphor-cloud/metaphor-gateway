# Example: one NAT instance per AZ

Deploys an independent Metaphor Gateway NAT instance in each availability
zone, keyed by the `availability_zones` map: each AZ gets its own instance,
Elastic IP, and a default route in that AZ's private route table.

Traffic stays zonal (no cross-AZ data transfer) and an AZ outage only
affects that AZ's private subnets. Note there is no automatic instance
replacement or failover between AZs; for a health-checked, self-healing
fleet use the `../gwlb` example.

```sh
cp terraform.tfvars.example terraform.tfvars
# edit terraform.tfvars
terraform init
terraform apply
```
