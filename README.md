# AWS EKS with Terraform and GitHub Actions

A small containerized Python app deployed to Amazon EKS. The infrastructure is written in Terraform, and GitHub Actions builds and releases the app.

This is a personal learning project. The environment is short-lived: I create it, test it and destroy it to control cost.

## How it works

```
git push
  -> GitHub Actions
  -> temporary AWS sign-in (OIDC)
  -> build Docker image
  -> push to Amazon ECR
  -> deploy to Amazon EKS
  -> wait for a healthy rollout
```

## What is inside

| Path | Purpose |
|---|---|
| `app/` | Python web app and Dockerfile |
| `terraform/` | Root configuration |
| `terraform/modules/vpc/` | VPC, public and private subnets in two zones, one NAT gateway |
| `terraform/modules/iam/` | Roles for the cluster, nodes and pipeline |
| `terraform/modules/eks/` | EKS cluster, node group, add-ons and pipeline access |
| `k8s/web.yaml` | Deployment, Service and Horizontal Pod Autoscaler |
| `.github/workflows/deploy.yml` | Build and deploy pipeline |

## Design choices

- No AWS access keys stored in GitHub. The pipeline assumes a role through OIDC, limited to this repository's main branch.
- Worker nodes run in private subnets.
- Readiness and liveness probes, and pod autoscaling configured for 2 to 5 replicas.
- CloudWatch observability add-on for metrics and logs.
- Terraform state kept in a versioned S3 bucket with locking.

## Run it yourself

This creates AWS resources that cost money.

You need the AWS CLI, Terraform 1.11 or newer, kubectl and an S3 bucket for state.

1. In `terraform/main.tf`, set your own state bucket name and GitHub OIDC subject.
2. If your AWS account has no GitHub OIDC provider, create one. This code expects to look up an existing provider.
3. Create the infrastructure:

   ```bash
   cd terraform
   terraform init
   terraform plan -out tfplan
   terraform apply tfplan
   ```

4. Add a GitHub repository variable named `DEPLOY_ROLE_ARN` with the value from `terraform output -raw deploy_role_arn`.
5. Run the `deploy` workflow from the Actions tab.

## Clean up

From the project folder:

```bash
aws eks update-kubeconfig --name p2-web --region us-east-1
kubectl delete -f k8s/web.yaml
terraform -chdir=terraform destroy
```

The state bucket and any leftover CloudWatch log groups are removed separately.

## Problems I solved

| Problem | Fix |
|---|---|
| `EntityAlreadyExists` for the GitHub OIDC provider | Referenced the existing provider with a Terraform data source |
| The pipeline never started | Moved the workflow into `.github/workflows` and matched its filename to the path filter |
| The run failed at the AWS sign-in step | Checked the role trust condition and the role variable, then re-ran successfully |

## Limitations and next steps

- One NAT gateway. Production would use one per zone.
- Pods autoscale, but nodes do not.
- The service is internal, with no public HTTPS endpoint.
- The pipeline checks Python syntax only. Tests, image scanning and a deployment approval are next.
