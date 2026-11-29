# Learner Lab: API Gateway, private Fargate, and external Cognito

```text
Browser (HTTPS) -> API Gateway HTTP API -> VPC Link -> internal ALB (HTTP)
    -> OAuth2 Proxy on a private ECS Fargate task -> application on localhost
Browser / OAuth2 Proxy <-> Cognito managed login and OIDC endpoints (HTTPS)
```

No public ALB, ACM certificate, custom DNS, CloudFront, Network Firewall, or Cognito resources are created in the lab account. TLS terminates at API Gateway; the private ALB listener is HTTP. Security groups only allow VPC Link → ALB → OIDC proxy, and ECS has no public IP. The OAuth2 Proxy authenticates website requests; API Gateway is not a JWT authorizer in this design.

## 1. Bootstrap in the Learner Lab account

Run Terraform from the repository root (`iac/`). If an older NLB/ALB stack was already deployed, do not apply this configuration against its state without reviewing the replacements and deletions in the plan. For a fresh deployment, use fresh state. Use the identity from the lab console (or its temporary CLI credentials), not an unrelated EC2 instance role. Terraform refuses to use credentials for any account other than `aws_account_id`.

```bash
aws sts get-caller-identity --region us-east-1 --output table
cp -n terraform.tfvars.example terraform.tfvars
# Set aws_account_id to the authorized lab account. Leave oidc unset and desired_count = 0.
terraform init
terraform plan -out=bootstrap.tfplan
terraform apply bootstrap.tfplan
terraform output -raw cognito_callback_url
```

Review the plan before applying. Bootstrap creates the HTTP API and ECR repository, but no API route, VPC, or compute. The lab identity needs permission to create the HTTP API, VPC Link, EC2 networking, ELB, ECR, ECS, and logs. ECS needs `iam:PassRole` for the pre-created `LabRole`, which must trust `ecs-tasks.amazonaws.com` and allow ECR pulls, CloudWatch Logs writes, and reading the designated Secrets Manager secret for task startup. Ask the lab administrator if those permissions are unavailable; this stack does not change IAM.

## 2. Configure Cognito in the authorized second account

Use the Cognito console in an account you are authorized to use. Create a dedicated user pool with self-registration disabled, set up a Cognito managed-login domain, and create a **confidential web app client with a client secret**. Enable the authorization code grant and the `openid` and `email` scopes. Set the allowed callback URL to the **exact** output from `cognito_callback_url` (it ends in `/oauth2/callback`). Create a test user with a verified email. Any eligible user in this dedicated pool can sign in to this app: do not reuse an open-registration pool.

Use the user pool issuer `https://cognito-idp.<pool-region>.amazonaws.com/<user-pool-id>` in Terraform, **not** the managed-login hostname. OAuth2 Proxy discovers the public authorization and token endpoints from the issuer. No cross-account IAM role, VPC connection, or resource share is needed for OIDC.

In **Secrets Manager in the lab account (`us-east-1`)**, create one JSON secret with the keys `client_secret` (the Cognito app client secret), `cookie_secret` (generate with `openssl rand -base64 32 | tr '+/' '-_'`), and `django_secret_key` (generate separately with `openssl rand -hex 32`). ECS injects `django_secret_key` as `SECRET_KEY` into the app container, so the key must exist even when running the nginx demo, which ignores it. Use the default Secrets Manager encryption key unless your administrator arranges KMS access. Copy only the secret **ARN** into tfvars; never put secret values in Terraform, source control, or shared logs.

## 3. Push images and deploy

The instructions below deploy the bundled nginx demo. To use the [Django app](https://github.com/Sherrilim/e-waste-django) instead, use its checkout as the Docker build context in place of `./demo` and set `container_port = 8000`. You can push to ECR manually or use the Django repository's GitHub Actions workflow. If you use the workflow, configure it for this ECR repository and use the `app_image_tag` from its run summary.

Use authorized lab-user credentials with ECR write access, not the read-only `LabRole`. On a machine with Docker and the same lab credentials:

```bash
REGION=us-east-1
REPO=$(terraform output -raw ecr_repository_url)
aws ecr get-login-password --region "$REGION" | \
  docker login --username AWS --password-stdin "${REPO%%/*}"

# Set APP_TAG to match app_image_tag in terraform.tfvars.
APP_TAG=app-v1
# The bundled nginx demo listens on 8080; set container_port = 8080 for this image.
docker build --platform linux/amd64 -t "$REPO:$APP_TAG" ./demo
docker push "$REPO:$APP_TAG"

# Set to an approved, patched oauth2-proxy release tag (not latest).
: "${PROXY_VERSION:?Set PROXY_VERSION to an approved oauth2-proxy release tag}"
docker pull --platform linux/amd64 "quay.io/oauth2-proxy/oauth2-proxy:$PROXY_VERSION"
docker tag "quay.io/oauth2-proxy/oauth2-proxy:$PROXY_VERSION" "$REPO:proxy-$PROXY_VERSION"
docker push "$REPO:proxy-$PROXY_VERSION"
```

Set the `oidc` object in tfvars (see the example), use matching image tags, and set `desired_count = 1` for the demo. Set `container_port` to the port your app actually listens on. Run `terraform plan -out=workload.tfplan` and review it before `terraform apply workload.tfplan`. This adds the private network and workload. The shared, single-AZ NAT gateway lets private tasks reach public Cognito endpoints, ECR, Secrets Manager, and Logs over HTTPS. NAT and ALB costs continue even when no task is running; plan an approved teardown when finished. ECR requires the images to be removed before Terraform can delete the non-empty repository.

Open the `application_url` output in a private browser window. A visit to `/` should redirect to Cognito; after login, the callback should return you to the page over HTTPS. Check that a new private window cannot load the page without signing in. Provisioning, image pulls, and the VPC Link can take several minutes. For failures, check API Gateway VPC Link status, ALB target health, ECS service events, and the `/ecs/<name>-lab` log group. The ALB `/ping` probe checks proxy reachability, not the full login or application flow.
