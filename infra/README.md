# Infrastructure

Terraform for running the API on AWS in `us-east-2`: ECS Express Mode on Fargate, RDS PostgreSQL 18, ECR, and secrets in SSM Parameter Store.

These resources cost money for as long as they exist. Set a billing alert before the first deploy, and destroy everything when you are done.

You need Docker, Terraform 1.11 or later, and the AWS CLI. Run all commands from this folder.

## Deploy

Sign in, then create the image repository. This is needed once, because the service can't start until its image exists.

```bash
aws login --region us-east-2
terraform init
terraform apply -target=aws_ecr_repository.app -var image_tag=none
```

Build and push the image, tagged with the current commit:

```bash
TAG=$(git rev-parse --short HEAD)
REPO=$(terraform output -raw ecr_repository_url)
aws ecr get-login-password --region us-east-2 | docker login --username AWS --password-stdin "${REPO%%/*}"
docker build --platform linux/arm64 -t "$REPO:$TAG" ..
docker push "$REPO:$TAG"
```

Create or update everything else:

```bash
terraform apply -var image_tag="$TAG"
terraform output service_url
```

The first deploy in a new AWS account can fail with `Unable to assume the service linked role`. AWS creates that role during the failed attempt, so run the same `apply` again.

To deploy a new version, commit it, then repeat the last two blocks. Tags can't be overwritten, so each commit is pushed once.

Check that it is running:

```bash
curl <endpoint from service_url>/actuator/health
```

## Destroy

This deletes the database and its data, without a backup.

```bash
terraform destroy -var image_tag=none
```

Terraform's state is stored only on this machine, in `terraform.tfstate`. Don't delete it while anything is running, or Terraform will lose track of what to destroy.
