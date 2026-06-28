# AWS Lambda + Terraform + GitHub Actions — Basic Exercise

## Objetivo

Desplegar una AWS Lambda Function usando Terraform como IaC y GitHub Actions como CI/CD, de forma que al hacer push a `main` se despliegue automáticamente la infraestructura y la función.

---

## 1. Requisitos

### 1.1 Locales (tu máquina)
| Herramienta | Versión mínima | Uso |
|---|---|---|
| Python 3.12+ | 3.12 | Runtime de la Lambda |
| Terraform | 1.6+ | Desplegar infraestructura |
| AWS CLI | 2.x | Autenticación local (opcional) |
| Git | 2.x | Control de versiones |

### 1.2 AWS (consola ya logueada)
- Cuenta AWS con permisos para crear:
  - IAM roles y políticas
  - Lambda functions
  - CloudWatch Logs

### 1.3 GitHub
- Repositorio: `cristiangomezdev/lambda-testing`
- Secret a configurar tras el `apply` local: `AWS_ROLE_ARN`

---

## 2. Arquitectura

```
┌─────────────────┐     ┌──────────────────┐     ┌───────────────┐
│  GitHub Push     │────>│ GitHub Actions   │────>│ Terraform     │
│  (main branch)   │     │ (.github/workflows) │     │ (apply)       │
└─────────────────┘     └──────────────────┘     └──────┬────────┘
                                                         │
                                                         v
                                               ┌─────────────────┐
                                               │  AWS Provider    │
                                               └────────┬────────┘
                                                         │
                                                  ┌──────┴──────┐
                                                  │   IAM Role   │
                                                  │  (execution) │
                                                  └──────┬──────┘
                                                         │
                                                  ┌──────┴──────┐
                                                  │   Lambda     │
                                                  │   Function   │
                                                  └─────────────┘
```

**Flujo (2 fases):**

**Fase A — Local (bootstrapping):**
1. `terraform apply` desde tu máquina (ya autenticada con AWS CLI)
2. Crea todo: OIDC Provider, IAM Role para GH Actions, Lambda, etc.
3. Tomas el `github_actions_role_arn` del output y lo pones como secret en GitHub
4. Haces push del código a `main`

**Fase B — GitHub Actions (automático):**
5. En adelante, cada push a `main` dispara GitHub Actions
6. GH Actions se autentica vía OIDC con el rol creado en Fase A
7. Jobs: `pytest` → `terraform fmt` → `terraform init` → `terraform validate` → `terraform apply`
8. Si hay cambios, se actualizan: IAM Role, Lambda, CloudWatch Logs
9. Se invoca la Lambda desde consola AWS o AWS CLI para probar

---

## 3. Estructura del proyecto

```
lambda-02/
├── .github/
│   └── workflows/
│       └── deploy.yml          # GitHub Actions pipeline
├── lambda/
│   ├── main.py                 # Código de la Lambda
│   └── requirements.txt        # Dependencias Python
├── terraform/
│   ├── main.tf                 # Provider + recursos
│   ├── variables.tf            # Variables de entrada
│   └── outputs.tf              # Outputs (lambda_arn, etc.)
├── test/
│   └── test_lambda.py          # Tests unitarios locales
├── planning.md                 # Este archivo
└── README.md                   # Instrucciones de uso
```

---

## 4. Tareas (SDD Tasks)

### [x] **FASE 1: Lambda Function** ✅
  - [x] Crear `lambda/main.py` con `lambda_handler`
  - [x] Crear `lambda/requirements.txt`
  - [x] Test `test/test_lambda.py` creado y pasando

### [x] **FASE 2: Terraform** ✅
  - [x] `terraform/main.tf` con provider, IAM roles, Lambda, CloudWatch, OIDC
  - [x] `terraform/variables.tf` (region, project_name, github_repo)
  - [x] `terraform/outputs.tf` (lambda_arn, lambda_name, github_actions_role_arn)
  - [x] `terraform init` + `terraform apply` local ejecutados (recursos en AWS existentes)

### [x] **FASE 2.5: Remote State (S3 Backend)** ✅
  - [x] Crear bucket S3: `lambda-02-tfstate-fdd69959`
  - [x] Crear tabla DynamoDB: `lambda-02-tfstate-lock`
  - [x] Agregar `backend "s3"` en `terraform/main.tf` con `use_lockfile`
  - [x] Migrar estado local a remoto con `terraform init -migrate-state`
  - [x] Permisos `s3:*` + `dynamodb:*` agregados al rol de GitHub Actions

### [ ] **FASE 3: GitHub Actions** 🔶
  - [x] `.github/workflows/deploy.yml` creado (jobs: test, terraform-plan, deploy)
  - [ ] Configurar secret `AWS_ROLE_ARN` en GitHub
  - [ ] Hacer push a `master` para probar el pipeline completo
  - [ ] *Nota: el workflow usa `master`, coincide con la rama local*

### [ ] **FASE 4: Despliegue y prueba**
  - [ ] Hacer push a `master` en GitHub
  - [ ] Verificar que GitHub Actions corre y usa el estado de S3
  - [ ] Invocar la Lambda desde consola AWS o AWS CLI
  - [ ] Verificar logs en CloudWatch

### [ ] **FASE 5: Limpieza (opcional)**
  - [ ] `terraform destroy` para eliminar todos los recursos

---

## 5. Detalle técnico de cada componente

### 5.1 Lambda (`lambda/main.py`)
- Runtime: Python 3.12
- Handler: `main.lambda_handler`
- Timeout: 10s
- Memoria: 128 MB
- Responde con un dict simple (se invoca desde consola o CLI)

Ejemplo de respuesta esperada:
```json
{
  "message": "Hello from Lambda!",
  "stage": "production"
}
```

### 5.2 Terraform (`terraform/main.tf`)
- **Providers**: `hashicorp/aws` ~> 5.0, `hashicorp/archive` ~> 2.0, `hashicorp/tls` ~> 4.0
- **Data sources**: `archive_file.lambda_zip`, `tls_certificate.github`
- **Recursos**:
  - `aws_iam_openid_connect_provider.github` — OIDC provider para GitHub
  - `aws_iam_role.github_actions` — rol que asumirá GitHub Actions
  - `aws_iam_role_policy.github_actions` — permisos para gestionar Lambda, IAM, Logs
  - `aws_iam_role.lambda_exec`
  - `aws_iam_role_policy_attachment.lambda_policy` (arn: `AWSLambdaBasicExecutionRole`)
  - `aws_lambda_function.hello`
    - Source: zip del directorio `lambda/`
  - `aws_cloudwatch_log_group.hello`

### 5.3 GitHub Actions (`.github/workflows/deploy.yml`)

Eventos:
- `push: { branches: [main] }`
- `pull_request: { branches: [main] }`

Jobs:
| Job | Trigger | Acción |
|---|---|---|
| `test` | push + PR | `pytest` |
| `terraform-plan` | PR | `terraform plan` (solo lectura) |
| `deploy` | push a main | `terraform apply -auto-approve` |

---

### 5.4 Configuración OIDC (automática vía Terraform)

El OIDC provider y el IAM Role para GitHub Actions se crean con `terraform apply` local. No tocas la consola AWS.

**Post-apply** solo debes:
1. Copiar el output `github_actions_role_arn`
2. Ir a GitHub → Settings → Secrets and variables → Actions
3. Crear secret: `AWS_ROLE_ARN` con ese valor

---

## 6. Comandos útiles

```bash
# Probar Lambda localmente
python -m pytest test/

# Validar Terraform
cd terraform && terraform fmt && terraform validate

# Plan (primera vez con github_repo)
terraform plan -var="region=sa-east-1" -var="github_repo=cristiangomezdev/lambda-testing"

# Apply
terraform apply -auto-approve -var="region=sa-east-1" -var="github_repo=cristiangomezdev/lambda-testing"

# Destroy
terraform destroy -auto-approve -var="region=sa-east-1" -var="github_repo=cristiangomezdev/lambda-testing"
```

---

## 7. Criterios de éxito

1. `terraform apply` se ejecuta sin errores
2. La Lambda aparece en la consola AWS
3. La invocación desde consola CLI devuelve el mensaje esperado
4. GitHub Actions completa el pipeline verde
5. Los logs aparecen en CloudWatch
