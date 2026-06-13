# Cloudflare WARP egress example

A single Metaphor Gateway NAT instance that egresses through a Cloudflare
Connector (WARP) tunnel instead of straight to the internet gateway.

The Connector token is read at boot from an SSM SecureString parameter. Create
it first:

```sh
aws ssm put-parameter --type SecureString \
  --name /metaphor-gateway/warp-token --value <connector-token>
```

Then deploy:

```sh
cp terraform.tfvars.example terraform.tfvars
# edit terraform.tfvars
terraform init
terraform apply
```

The `instance` module attaches an instance profile that can read and decrypt
that parameter (`ssm:GetParameter` + `kms:Decrypt` scoped to the SSM service).
At boot the gateway registers the Connector and routes egress through
Cloudflare; RFC1918 and link-local ranges are excluded from the tunnel, so VPC,
IMDS, and SSM management traffic stay local. The public subnet and public IP are
still required for the boot-time SSM fetch and to reach Cloudflare's edge before
the tunnel comes up.

To go back to direct internet egress, leave `warp_token_ssm_parameter` unset
(the module then creates no IAM role and adds no WARP user data).
