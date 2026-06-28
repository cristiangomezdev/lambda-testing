# lambda-02

Ejercicio básico de AWS Lambda + Terraform + GitHub Actions (OIDC).

---

## Stack

| Componente | Tecnología |
|---|---|
| Runtime | Python 3.12 |
| IaC | Terraform (hashicorp/aws ~> 5.0, archive ~> 2.0, tls ~> 4.0, random ~> 3.0) |
| CI/CD | GitHub Actions con OIDC (sin access keys) |
| Repo | `cristiangomezdev/lambda-testing` |
| Región | `sa-east-1` (São Paulo) |

## Arquitectura

```
Local (terraform apply)
  └── AWS
       ├── OIDC Identity Provider (GitHub)
       ├── IAM Role — GitHub Actions (con permisos S3 + DynamoDB)
       ├── IAM Role — Lambda Execution
       ├── Lambda Function
       ├── CloudWatch Log Group
       ├── S3 Bucket       ← Remote state
       └── DynamoDB Table  ← State lock (opcional)
```

**Flujo en 2 fases:**

1. **Local** — `terraform apply` desde tu máquina autenticada con AWS CLI. Crea todo (OIDC, roles, lambda, logs, S3 bucket para estado remoto).
2. **GitHub Actions** — Push a `master` dispara: `pytest` → `terraform apply` autenticado vía OIDC. El estado se comparte via S3 (ya no es local).

## Estructura

```
lambda-02/
├── .github/workflows/deploy.yml   # Pipeline CI/CD
├── lambda/
│   ├── main.py                    # Lambda handler
│   └── requirements.txt
├── terraform/
│   ├── main.tf                    # Provider + todos los recursos (incluye backend S3)
│   ├── variables.tf               # region, project_name, github_repo
│   └── outputs.tf                 # lambda_arn, lambda_name, github_actions_role_arn, tfstate_bucket
├── test/
│   └── test_lambda.py             # pytest (1 test, passing)
├── planning.md                    # Documento de planificación SDD
└── README.md                      # Este archivo
```

## Setup paso a paso

> **Nota:** El bucket S3 para remote state ya existe (`lambda-02-tfstate-fdd69959`).  
> Si arrancás desde cero, primero creá el bucket:  
> `aws s3 mb s3://lambda-02-tfstate-<sufijo> --region sa-east-1`  
> y actualizá el `backend "s3"` en `terraform/main.tf`.

### 1. Terraform local (bootstrapping)

```bash
cd terraform
terraform init
terraform apply \
  -var="region=sa-east-1" \
  -var="github_repo=cristiangomezdev/lambda-testing"
```

Esto crea:
- `aws_iam_openid_connect_provider.github` — OIDC provider para GitHub
- `aws_iam_role.github_actions` — rol que asumirá GitHub Actions (permisos Lambda, IAM, Logs, S3, DynamoDB)
- `aws_iam_role_policy.github_actions` — permisos para gestionar Lambda, IAM, Logs, S3, DynamoDB
- `aws_iam_role.lambda_exec` — rol de ejecución de la Lambda
- `aws_lambda_function.hello` — función Lambda (`lambda-02-hello`)
- `aws_cloudwatch_log_group.hello` — logs con retención de 7 días
- `aws_s3_bucket.tfstate` — bucket para remote state (`lambda-02-tfstate-*`)
- `aws_dynamodb_table.tfstate_lock` — tabla para state locking (`lambda-02-tfstate-lock`)

### 2. Configurar GitHub secret

Del output de `terraform apply`, copiar `github_actions_role_arn` y agregarlo como secret en:

```
GitHub → Settings → Secrets and variables → Actions → New repository secret
Name: AWS_ROLE_ARN
Value: <arn del output>
```

### 3. Push a GitHub

```bash
git remote add origin https://github.com/cristiangomezdev/lambda-testing.git
git push -u origin master
```

### 4. Verificar CI/CD

- GitHub Actions ejecuta: `test` → `deploy`
- El job `deploy` asume el rol OIDC y ejecuta `terraform apply`

### 5. Probar la Lambda

```bash
aws lambda invoke --function-name lambda-02-hello response.json
cat response.json
# {"message": "Hello from Lambda!", "stage": "production"}
```

### 6. Logs

Consola AWS → CloudWatch → Log groups → `/aws/lambda/lambda-02-hello`

### 7. Limpieza

```bash
cd terraform
terraform destroy \
  -var="region=sa-east-1" \
  -var="github_repo=cristiangomezdev/lambda-testing"
```

## Decisiones de diseño

| Decisión | Opción descartada | Motivo |
|---|---|---|
| Sin API Gateway | API Gateway REST | Versión más simple, se prueba vía CLI/consola |
| OIDC en Terraform | OIDC manual por consola AWS | Todo desde IaC, cero manual |
| `github_repo` como variable | Hardcodeado | Reutilizable para otros repos |
| `github.repository` en workflow | Variable estática | Siempre coincide con el repo actual |
| S3 backend para estado | Estado local | Compartido entre local y CI/CD; sin conflictos |
| `use_lockfile` en vez de DynamoDB | DynamoDB para lock | Más simple, evita warning de deprecación |

## Comandos útiles

```bash
# Tests
python -m pytest test/

# Terraform
cd terraform && terraform fmt && terraform validate

# Plan/apply con variables
terraform plan -var="region=sa-east-1" -var="github_repo=cristiangomezdev/lambda-testing"
terraform apply -auto-approve -var="region=sa-east-1" -var="github_repo=cristiangomezdev/lambda-testing"
terraform destroy -auto-approve -var="region=sa-east-1" -var="github_repo=cristiangomezdev/lambda-testing"

# Migrar estado local → S3 (si arrancás de cero)
terraform init -migrate-state -force-copy

# Invocar Lambda
aws lambda invoke --function-name lambda-02-hello response.json && cat response.json
```
