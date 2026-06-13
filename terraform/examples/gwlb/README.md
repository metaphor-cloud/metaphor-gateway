# Example: GWLB fleet across multiple AZs

Deploys the full highly available Metaphor Gateway architecture via the
`gwlb` module: a Gateway Load Balancer with one endpoint per AZ, an Auto
Scaling group of dual-ENI NAT instances with gossip-based flow state sync,
and default routes from your private route tables to the GWLB endpoints.

Instances are health checked (HTTP 8080 `/health`) and replaced
automatically; gossip lets a replacement take over mid-life flows from its
AZ peers.

The `eips_per_az` variable picks the egress IP contract (ephemeral, stable
per AZ, or a strict allowlistable pool); see the comments in
`terraform.tfvars.example`.

```sh
cp terraform.tfvars.example terraform.tfvars
# edit terraform.tfvars
terraform init
terraform apply
```
