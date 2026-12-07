# AWS EKS with Terraform and GitHub Actions

![Terraform](https://img.shields.io/badge/IaC-Terraform-7B42BC)
![AWS](https://img.shields.io/badge/Cloud-AWS%20EKS-FF9900)
![Kubernetes](https://img.shields.io/badge/Orchestration-Kubernetes-326CE5)
![CI/CD](https://img.shields.io/badge/CI%2FCD-GitHub%20Actions-2088FF)

A containerized Python app running on Amazon EKS. The infrastructure is written as reusable Terraform modules, and a GitHub Actions pipeline builds and releases the app using temporary AWS credentials (OIDC), with no stored access keys.

This is a personal learning project. The environment is short-lived: I create it, test it and destroy it to control cost.

## Architecture

```mermaid
flowchart TB
    dev([Developer]) -->|git push| gh[GitHub repository]
    gh --> ga[GitHub Actions]
    ga -->|OIDC: temporary credentials| role[IAM deploy role]
    ga -->|docker push| ecr[(Amazon ECR)]
    ga -->|kubectl apply| eks

    subgraph aws[AWS us-east-1]
        role
        ecr
        subgraph vpc[VPC 10.20.0.0/16]
            igw[Internet gateway]
            subgraph pub[Public subnets, 2 zones]
                nat[NAT gateway]
            end
            subgraph priv[Private subnets, 2 zones]
                eks[EKS control plane]
                nodes[Worker nodes<br/>t3.small x2 to 3]
                pods[web pods x2 to 5]
            end
        end
        cw[CloudWatch<br/>Container Insights]
        s3[(S3: Terraform state<br/>versioned + locked)]
    end

    eks --> nodes --> pods
    nodes -->|outbound| nat --> igw
    nodes -->|pull image| ecr
    nodes -.->|metrics and logs| cw
```

## Delivery pipeline

```mermaid
flowchart LR
    A[Push to main] --> B[Checkout and<br/>syntax check]
    B --> C[Assume AWS role<br/>via OIDC]
    C --> D[Build image<br/>tagged with commit]
    D --> E[Push to ECR]
    E --> F[Apply k8s manifest]
    F --> G{Rollout healthy<br/>within 180s?}
    G -->|yes| H[Run succeeds]
    G -->|no| I[Run fails]
```

## Self-healing and autoscaling

```mermaid
flowchart LR
    R[Readiness probe fails] --> N1[Pod gets no traffic]
    L[Liveness probe fails] --> N2[Container restarts]
    K[Pod deleted or node lost] --> N3[Deployment starts a replacement]
    C[Average CPU above 60%] --> N4[Autoscaler adds pods, up to 5]
```

## What is inside

| Path | Purpose |
|---|---|
| `app/` | Python web app and Dockerfile |
| `terraform/` | Root configuration and remote state |
| `terraform/modules/vpc/` | VPC, public and private subnets in two zones, one NAT gateway |
| `terraform/modules/iam/` | Roles for the cluster, nodes and pipeline |
| `terraform/modules/eks/` | EKS cluster, node group, add-ons and pipeline access |
| `k8s/web.yaml` | Deployment, Service and Horizontal Pod Autoscaler |
| `.github/workflows/deploy.yml` | Build and deploy pipeline |

## Design choices

| Choice | Reason |
|---|---|
| OIDC instead of access keys | Credentials are temporary and limited to this repository's main branch |
| Nodes in private subnets | Servers are not directly reachable from the internet |
| Remote state in versioned S3 with locking | State is shared, recoverable and protected from simultaneous changes |
| Existing OIDC provider looked up with a `data` source | An account allows only one, so the project does not create or delete it |
| Image tagged with the commit | Every release can be traced and rolled back |
| Standard-support EKS version | Avoids the higher extended-support price |

## Results

Replace each bracket with what you observed.

| Test | Result |
|---|---|
| Pipeline run | [green, duration] |
| Pod replacement after deletion | [seconds] |
| Autoscaling | [from N to N pods in N minutes] |
| `terraform plan` after apply | [No changes] |

Screenshots: `docs/`

## Run it yourself

This creates AWS resources that cost money, roughly $0.20 an hour while it runs.

You need the AWS CLI, Terraform 1.11 or newer and kubectl.

1. Create an S3 bucket for state, then set its name and your GitHub OIDC subject in `terraform/main.tf`.
2. This code looks up an existing GitHub OIDC provider. If your account has none, change the data source to a resource.
3. Build the infrastructure:

   ```bash
   cd terraform
   terraform init
   terraform plan -out tfplan
   terraform apply tfplan
   ```

4. Add a GitHub repository variable named `DEPLOY_ROLE_ARN` with the value from `terraform output -raw deploy_role_arn`.
5. Run the `deploy` workflow from the Actions tab.

## Clean up

```bash
aws eks update-kubeconfig --name p2-web --region us-east-1
kubectl delete -f k8s/web.yaml
terraform -chdir=terraform destroy
```

Then delete leftover CloudWatch log groups and, if finished, the state bucket.

## Problems I solved

| Problem | Fix |
|---|---|
| `EntityAlreadyExists` for the GitHub OIDC provider | Referenced the existing provider with a Terraform data source |
| The pipeline never started | Moved the workflow into `.github/workflows` and matched its filename to the path filter |
| The run failed at the AWS sign-in step | Checked the role trust condition and the role variable, then re-ran successfully |

## Limitations and next steps

- One NAT gateway. Production would use one per zone.
- Pods autoscale, but nodes do not. Cluster Autoscaler or Karpenter would add that.
- The service is internal, with no public HTTPS endpoint. An ingress with TLS is next.
- The pipeline checks Python syntax only. Tests, image scanning and a deployment approval are next.
