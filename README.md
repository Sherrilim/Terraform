# AWS ECS Fargate — external DNS, optional public NLB, ingress firewall

This is a revision of the two-AZ ingress-only firewall project. It does not create or update Route 53 hosted zones, DNS records or certificate validation records. It assumes internet-facing access because the network access requirement has not yet been confirmed. This is not an intranet-only deployment and creates no VPN, Direct Connect or Transit Gateway.

## Architecture and modes

Default (`enable_nlb = true`):

```text
Browser -- DNS lookup --> external/corporate DNS
Browser -- HTTPS --> Internet Gateway --> Network Firewall (same AZ)
    --> public NLB (static Elastic IP in each AZ, TCP 80/443)
    --> internal ALB (TLS termination, Cognito authentication)
    --> ECS Fargate tasks in private subnets

ECS tasks / internal ALB --> shared public NAT --> IGW --> internet
ECS tasks --> ECR API / ECR Docker / CloudWatch Logs interface endpoints
ECS tasks --> S3 gateway endpoint (ECR image layers)
ECS tasks --> optional Cognito API interface endpoint
```

The ALB's internet-initiated OAuth token and userinfo calls use NAT in NLB mode. The Cognito hosted login is public and the user's browser must be able to reach it. The Cognito API endpoint is **not** the hosted login/token endpoint. The firewall inspects both directions of client connections to the public NLB; NAT internet traffic and replies are not inspected. NLB-to-ALB and ALB-to-ECS traffic remain VPC-local. The NLB uses native ALB target groups, with TCP pass-through; TLS terminates on the ALB, not the NLB.

Alternative (`enable_nlb = false`): IGW → same-AZ firewall → public ALB → private ECS. No NLB, no NLB EIPs and no NLB subnets are created. The public ALB's response traffic and its own OAuth HTTPS requests pass through the firewall; ECS NAT egress still bypasses it. An NLB is not required merely because Route 53 is unavailable. Choose the mode before initial deployment; switching modes on a running stack can replace the ALB and interrupt ingress.

## Subnets and routing

Default VPC 10.0.0.0/16, Singapore region (`ap-southeast-1`):

| Subnet tier | AZ A | AZ B |
|---|---|---|
| Public NLB (optional) | 10.0.40.0/24 | 10.0.41.0/24 |
| ALB (internal with NLB; public otherwise) | 10.0.0.0/24 | 10.0.1.0/24 |
| Private ECS | 10.0.10.0/24 | 10.0.11.0/24 |
| Public NAT | 10.0.20.0/24 | None |
| Dedicated firewall | 10.0.30.0/24 | 10.0.31.0/24 |

| Route table | Destination | NLB enabled | NLB disabled |
|---|---|---|---|
| IGW edge | NLB CIDR per AZ | Same-AZ firewall endpoint | No NLB |
| IGW edge | ALB CIDR per AZ | Implicit local route | Same-AZ firewall endpoint |
| IGW edge | NAT CIDR | Implicit local route | Implicit local route |
| Firewall subnet | 0.0.0.0/0 | IGW | IGW |
| Public NLB subnet | 0.0.0.0/0 | Same-AZ firewall endpoint | No NLB |
| ALB subnet | 0.0.0.0/0 | Shared NAT | Same-AZ firewall endpoint |
| NAT subnet | 0.0.0.0/0 | IGW | IGW |
| ECS subnet | 0.0.0.0/0 | Shared NAT | Shared NAT |
| ECS subnet | S3 prefix list | S3 gateway endpoint | S3 gateway endpoint |

All subnet tables retain the VPC-local route. Interface endpoints use private ECS subnets. Both ECS AZs (and internal ALB AZs in NLB mode) share one **zonal** public NAT, an explicit cost/availability trade-off: failure of its AZ can remove internet egress from both AZs, including ALB OAuth calls in NLB mode. Cross-AZ charges can apply. In NLB mode there are three EIPs (two ingress NLB EIPs, one NAT EIP); the NAT address is for outbound connections only. Review EIP quotas and recurring AWS costs.

## Modules

- `vpc`: VPC, IGW, seven or nine subnets.
- `nat`: one public NAT and one Elastic IP.
- `network-firewall`: endpoint in each AZ, starter TCP policy, flow and alert logs.
- `routing`: IGW edge routing and per-subnet routes.
- `security-groups`: optional NLB, ALB, ECS and interface endpoint rules. In NLB mode the ALB ingress only references the NLB security group; ECS ingress only references the ALB security group.
- `nlb`: optional internet-facing NLB, one EIP per AZ, TCP 80/443 listeners, ALB target groups and attachments.
- `alb`: HTTPS certificate, Cognito authentication, HTTP redirect, IP target group. In NLB mode `/_nlb-health` on HTTP returns only a fixed 200 response so the NLB can probe the ALB without login. This monitors listener reachability, not ECS application health; the ALB separately checks ECS targets.
- `endpoints`: ECR API, Docker, CloudWatch Logs, optional Cognito API, S3 gateway.
- `ecr`: private registry, immutable tags, scan-on-push.
- `cognito`: user pool, confidential OAuth code client, hosted login; self-signup disabled.
- `ecs`: Fargate service, task definition, execution and application IAM roles, CloudWatch logging.

There are no Route 53 or ACM provisioning modules. An existing issued ACM certificate is an input, ensuring the deployment cannot block waiting for an unavailable DNS provider.

## Prerequisites: DNS and HTTPS certificate

Choose a hostname under a DNS domain you control, e.g. `app.example.com`. For public access, arrange public DNS service outside Route 53; a corporate DNS server can also resolve it for internal users who have internet connectivity. Request an ACM public certificate for a publicly validatable domain in the **same AWS region/account** as the ALB, or import an organisation-provided certificate into ACM. Clients must trust its issuer and the certificate must match the application hostname. An internal-only name cannot receive a publicly trusted ACM certificate through private DNS validation alone. Do not share private keys or put them in tfvars.

For a new ACM public certificate, use the console or these AWS CLI commands (substitute a real domain):

```bash
REGION=ap-southeast-1
DOMAIN=app.example.com
CERT_ARN=$(aws acm request-certificate --region "$REGION" \
  --domain-name "$DOMAIN" --validation-method DNS \
  --query CertificateArn --output text)
aws acm describe-certificate --region "$REGION" \
  --certificate-arn "$CERT_ARN" \
  --query 'Certificate.DomainValidationOptions[].ResourceRecord'
```

Once ACM returns the validation CNAME, ask the external authoritative DNS administrator to create it. Rerun describe-certificate if the record is not yet available. Preserve it for renewal. Confirm `ISSUED` before running Terraform:

```bash
aws acm describe-certificate --region "$REGION" \
  --certificate-arn "$CERT_ARN" --query Certificate.Status --output text
```

Alternatively use your existing imported/issued certificate ARN. The application DNS record and ACM validation CNAME are different records. No ACM or DNS write permissions are needed by Terraform for those resources; the deployment identity still needs appropriate ELB, EC2, Network Firewall, ECS, IAM, Cognito and related permissions. It also needs permission to describe the Cognito user pool client and create applicable service-linked roles.

## Deploy

Requires Terraform >=1.6 <2.0, AWS provider 5.99.x, AWS CLI and Docker for the demo build. Use the AWS credentials/profile for the intended account. Use a unique project name and Cognito hosted domain prefix. If deploying outside Singapore, override the AZ-keyed subnet map. Verify private endpoint service availability (set `enable_cognito_api_endpoint = false` if needed).

```bash
aws sts get-caller-identity
cp terraform.tfvars.example terraform.tfvars
# Edit certificate_arn, app_domain, cognito_domain_prefix, allowed_ingress_cidrs.
# Choose enable_nlb before deploying. Keep desired_count = 0 initially.
terraform init
terraform fmt -recursive
terraform validate
terraform plan -out=bootstrap.tfplan
terraform apply bootstrap.tfplan
```

### Configure external application DNS

```bash
terraform output external_dns_record
terraform output -raw ingress_dns_name
terraform output nlb_public_ips
terraform output -raw application_url
```

Preferred: create an external DNS CNAME for `app.example.com` pointing to `ingress_dns_name` (the AWS-generated NLB DNS name by default). This allows the AWS load balancer DNS name to reflect AZ health. If your DNS team specifically requires fixed addresses, create two A records for the same hostname, one for each `nlb_public_ips` value; static A records do not automatically reflect AWS DNS health-based removal of a zonal address. If NLB is disabled use the public ALB DNS name as the CNAME target; do not use resolved ALB IPs as fixed A records. Use a non-apex hostname or a DNS-provider-supported alias mechanism.

Users browse `https://app.example.com`, not the NLB IP or its AWS hostname. Access by IP alone will not match the normal hostname certificate or Cognito callback. Before DNS is ready, for a one-IP connectivity test preserving the correct hostname/SNI (not a full browser login test):

```bash
curl -v --resolve app.example.com:443:REPLACE_WITH_NLB_EIP https://app.example.com/
```

Expect a Cognito redirect. A complete browser login requires working name resolution and reachable Cognito hosted login. No VPN or intranet connection is required for this public ingress design; network allowlists and corporate internet policy may restrict who can connect. For private-only ingress a different design with VPN/Direct Connect and internal load balancers/routing is required.

### Push image and start ECS

```bash
REGION=ap-southeast-1
REPO=$(terraform output -raw ecr_repository_url)
REGISTRY=${REPO%%/*}
aws ecr get-login-password --region "$REGION" | \
  docker login --username AWS --password-stdin "$REGISTRY"
docker build --platform linux/amd64 -t "$REPO:v1" ./demo
docker push "$REPO:v1"
```

Set `desired_count = 2` in tfvars, then:

```bash
terraform plan -out=app.tfplan
terraform apply app.tfplan
```

The demo listens on 8080. Replace it with your audited app; change container_port and health_check_path consistently. Later releases must use a new immutable image tag. Two tasks are a baseline, not a guaranteed one per AZ during deployments or failures.

### Test login and health

Create a test user using the Cognito console or CLI (replace email):

```bash
POOL=$(terraform output -raw cognito_user_pool_id)
aws cognito-idp admin-create-user --region "$REGION" --user-pool-id "$POOL" \
  --username user@example.com --user-attributes Name=email,Value=user@example.com \
  --desired-delivery-mediums EMAIL
```

Check the target groups in the AWS console, verify both AZs, then browse the application URL and finish login. Verify ECS-initiated egress uses the NAT EIP and ingress flow logs show the NLB or public ALB path. Inspect routes and ECS service events:

```bash
aws ec2 describe-route-tables --region "$REGION" \
  --filters "Name=vpc-id,Values=$(terraform output -raw vpc_id)"
aws ecs describe-services --region "$REGION" \
  --cluster "$(terraform output -raw ecs_cluster_name)" \
  --services "$(terraform output -raw ecs_service_name)"
aws logs tail /aws/network-firewall/webapp/flow --region "$REGION" --since 30m
```

## Existing deployment warning

This package is designed for a fresh deployment. Do not apply it unchanged over a live earlier stack. Removing `module.dns` and `module.acm` from existing state can plan deletion of DNS records and certificates; a public-to-internal ALB change also replaces the ALB. Plan a staged cutover, preserve the existing state/backend, back up state securely, and explicitly retain/import or transfer ownership of the old certificate and records if required. Inspect the plan before any change. Avoid creating duplicate default routes during route-table migrations. The NLB can be disabled for a new deployment, but that is not a zero-downtime feature toggle.

## Security boundaries and validation

- Ingress firewall is a starter strict-order TCP port allow policy, not a production IPS, WAF, TLS inspection or domain allowlist. A pass rule stops further stateful evaluation of that flow. ALB-to-ECS is HTTP; applications using ALB identity headers must verify the signed JWT and signer ARN. Restrict allowed ingress CIDRs to approved client public IP ranges where appropriate. Public DNS is not an access control.
- ECS has no public IP and no app IAM permissions by default. ECS SG permits configured TCP egress (443 always allowed); endpoints use default policies. Scope endpoint policies and app IAM as needed. The optional Cognito API endpoint does not replace public OAuth connectivity.
- No VPN, Direct Connect, WAF, database, autoscaling, enforced MFA, CI/CD, remote backend or corporate DNS integration is provisioned. Use encrypted remote state and locking for shared environments; state contains Cognito client secrets. Do not commit credentials, state or populated tfvars. Review quotas/costs and security posture.
- ECR force-delete is disabled. Preserve images/data before intentional teardown.
- Validation: static module input, reference, subnet overlap and ZIP checks. Terraform and AWS provider downloads are unavailable in the authoring environment; no actual `terraform validate`, plan or AWS apply was performed. Validate both modes in your account before production.

## AWS references

- NLB with ALB target: https://docs.aws.amazon.com/elasticloadbalancing/latest/network/application-load-balancer-target.html
- NLB security groups: https://docs.aws.amazon.com/elasticloadbalancing/latest/network/load-balancer-security-groups.html
- Ingress firewall: https://aws.amazon.com/blogs/networking-and-content-delivery/design-your-firewall-deployment-for-internet-ingress-traffic-flows/
- ALB Cognito authentication: https://docs.aws.amazon.com/elasticloadbalancing/latest/application/listener-authenticate-users.html
- External DNS certificate validation: https://docs.aws.amazon.com/acm/latest/userguide/dns-validation.html
- NAT resilience: https://docs.aws.amazon.com/vpc/latest/userguide/nat-gateway-basics.html
