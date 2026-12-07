# Spec — Fase 0.5: Paso 0 de AWS (cuenta, guardrails de costo, bootstrap y CI)

> **Fuente de verdad de la Fase 0.5.** Derivado de `docs/aws/AWS-PLAN.md` §1 (guardrails)
> y §12 (roadmap, fila **0.5**), y de `CLAUDE.md` (cost guardrail, convenciones). El código
> se deriva de este spec; si un requisito cambia, se edita aquí primero y se regenera lo
> afectado. Las tareas manuales de consola están en
> [`docs/aws/RUNBOOK.md`](../docs/aws/RUNBOOK.md) — este documento solo referencia sus
> pasos y define los criterios de verificación (§6).
>
> Estado: **aprobado, en ejecución** (cuenta creada el <fecha>). Ejecución en curso
> siguiendo [`docs/aws/RUNBOOK.md`](../docs/aws/RUNBOOK.md) (tareas manuales) y el
> desglose de §5 (tareas de código).
> Fase anterior: Fase 0 (completada, ver `specs/phase-0.md`). Fase siguiente: Fase 1
> (`specs/phase-1.md`, aún no escrita; ver `docs/aws/AWS-PLAN.md` §12).
>
> **Revisión v2** (tras comentarios de diseño): corrige el argumento de "dependencia
> circular" del estado de Terraform (§4.1), separa el usuario humano del rol de
> administración con MFA (§4.2), ajusta permisos y *trust policy* del rol OIDC (§4.3),
> corrige el conteo de actividades de crédito y el manejo del budget (§4.5), vuelve
> bloqueante tflint/checkov (§4.4), y mueve el runbook manual a su propio archivo (§4.6).
>
> **Revisión v3** (2026-12-03, cuenta real abierta — reemplaza el modelo de v1/v2, no lo
> complementa): la cuenta no sigue el modelo clásico de IAM que asumían v1/v2. Nace con
> **AWS-managed IAM Identity Center** y una **región de origen fija** (`us-east-2`, no
> `us-east-1`), sin usuario IAM ni access keys posibles — hallazgo empírico, sin
> confirmación en documentación oficial de AWS (ver `docs/aws/AWS-PLAN.md` §1.1). Se
> reemplaza el modelo de identidad de §3.2/§4.2 (usuario `diego-admin` + rol
> `moneypulse-admin` asumido con MFA) por acceso humano directo vía `aws login` al rol
> `AccountFullAccessRole` ya existente; se elimina la *deny policy* de región propia (ya
> la impone AWS a nivel de cuenta, no Terraform); se añade §4.7 (hallazgos de identidad,
> fuentes y preguntas abiertas) y se rellena la tabla de hallazgos de §6.

---

## 1. Outcomes

Resultados observables al terminar la fase. No describen implementación.

1. **Cuenta operativa con guardrails de costo activos.** Existe una cuenta AWS en **Free
   plan**, con login humano único vía IAM Identity Center (MFA + passkey) — no hay usuario
   IAM `diego-admin` ni access keys, ver §4.2 — y verificación en dos pasos fuerte
   (app/passkey) en el Gmail de recuperación de la cuenta (root, §4.7 — sin tocar la
   contraseña de root hasta confirmación de soporte). Acceso bloqueado por AWS a cualquier
   región distinta de `us-east-2` **a nivel de cuenta** (no impuesto por Terraform, §4.2),
   y un *Zero-spend budget* + un budget mensual de USD 5 con alertas al 50/80/100 %, ambos
   bajo control de Terraform.
2. **Estado remoto de Terraform operativo en S3.** `infra/terraform/bootstrap/` existe, se
   aplicó una primera vez con backend local, y su estado quedó **migrado a un backend S3**
   con *locking* nativo — ya no queda ningún estado local de ningún módulo.
3. **GitHub Actions puede hacer `terraform plan` sin llaves de acceso de larga vida.**
   Existe un rol IAM asumible vía OIDC, con *trust policy* acotada a `aud` + `sub` de este
   repositorio en `main`, y permisos de solo lectura más el mínimo necesario para el
   *lockfile* de S3.
4. **CI corre en cada push y PR, y bloquea en hallazgos de infraestructura.**
   `.github/workflows/ci.yml` construye y prueba `transaction-api`/`transaction-processor`
   (Testcontainers reales) y `apps/web`, y **falla** el pipeline si tflint o checkov
   encuentran algo no suprimido explícitamente.
5. **Runbook manual ejecutado.** Todas las tareas de
   [`docs/aws/RUNBOOK.md`](../docs/aws/RUNBOOK.md) están marcadas como completadas, con la
   evidencia mínima necesaria registrada (sin secretos).
6. **Datos de entrada para fases futuras registrados.** La cuota de concurrencia de Lambda,
   el *throttle* de cuenta de API Gateway, y la disponibilidad de EKS, MSK y Bedrock en
   esta cuenta quedan anotados en §6 (alimentan `docs/aws/AWS-PLAN.md` §14 A1 y A6).

---

## 2. Límites de scope

Fuera de la Fase 0.5. Cada exclusión indica la fase donde entra (ver `docs/aws/AWS-PLAN.md` §12).

| Excluido | Entra en | Por qué no aquí |
|---|---|---|
| Lambda `janitor` + EventBridge Scheduler (higiene de costo automatizada: apagar RDS fuera de horario) | Fase 1 | El janitor gestiona RDS; no tiene nada que apagar/encender hasta que RDS exista (Fase 1, AWS-PLAN.md §12). La rutina de cierre de sesión es manual hasta entonces (`RUNBOOK.md`). |
| RDS, Cognito, S3+CloudFront para la PWA, HTTP API + JWT, Lambda `read-api` | Fase 1 | Primer recurso de **producto** desplegado en AWS; Fase 0.5 es solo cuenta + guardrails + pipeline, cero recursos de aplicación. |
| SQS, DynamoDB, EventBridge bus, SNS, Lambda `categorizer`/`ledger-writer` | Fase 2 | Núcleo event-driven; depende de que RDS (Fase 1) ya exista. |
| mTLS, REST API webhooks, WebSocket API, KMS (cifrado de `accountId`), Secrets Manager (rotación RDS), WAF opcional | Fase 4 | Seguridad de aplicación; no hay aplicación desplegada todavía. |
| CloudTrail, Athena sobre CloudTrail | Fase 5 | Observabilidad; depende de que haya algo que auditar más allá de la cuenta misma. |
| Resumen mensual, data lake (S3 Parquet/Glue/Athena), ECS Fargate, AppConfig opcional | Fase 6–7 | Fuera del camino crítico de esta fase por definición (AWS-PLAN.md §0). |
| Lab EKS / MSK: creación real de clúster | Fase 7 | En Fase 0.5 **solo se verifica elegibilidad** por Billing (outcome 6, `RUNBOOK.md` §3) — nunca el asistente de creación. |
| Módulos de Terraform más allá de `bootstrap/` (`api-rest-mtls`, `rds`, `dynamodb`, `sqs-with-dlq`, …) | Fases 1+ | Se escriben cuando la fase que los necesita llega. |
| `terraform apply` ejecutado desde GitHub Actions | Nunca en CI — ver §4.3 | `apply` siempre lo corre el humano, con `AccountFullAccessRole` (`aws login --profile mp`, §4.2). El workflow de *deploy* con aprobación manual (`deploy-always-on.yml`, AWS-PLAN.md §11) es de una fase posterior. |

**Regla de scope** (heredada de `specs/phase-0.md` §2): ningún cambio de esta fase debe
introducir dependencias, configuración o abstracciones cuyo único propósito sea una fase
posterior.

---

## 3. Constraints

Reglas que esta fase debe respetar. Derivadas de `CLAUDE.md` y `docs/aws/AWS-PLAN.md` §1, §9, §11.

### 3.1 Cuenta y guardrails de costo
- **Free plan únicamente** (nunca Paid plan) — AWS-PLAN.md §1.1.
- **Esta cuenta ya nace con AWS-managed IAM Identity Center** y una estructura tipo
  Organization (hallazgo empírico de esta sesión, sin confirmar en doc oficial de AWS —
  AWS-PLAN.md §1.1, §4.7). A diferencia de v1/v2 de este spec, esto **no** se evitó ni se
  puede evitar: no fue una elección de diseño. Regla vigente: **no crear una Organization
  propia, no tocar "Proyectos"/"Equipo" en la consola, no ampliar Identity Center** más
  allá de lo que ya existe (CLAUDE.md, guardrail de identidad).
- Región única: **`us-east-2`** — impuesta por AWS **a nivel de cuenta** (mensaje de la
  AWS CLI: "the home region for this account is us-east-2. Regional services outside the
  home region are denied"; fuente: observación directa en esta cuenta, no doc oficial —
  §4.7), no por una *deny policy* que este proyecto deba crear (a diferencia de v1/v2
  de este spec, ver §3.2 y §4.2).
- Todo recurso de Terraform lleva las etiquetas `project=moneypulse`, `owner=diego`, y
  `env=always-on|lab`; **`ttl=<fecha>` para recursos efímeros, `ttl=none` para recursos
  permanentes** (el bucket de estado, el rol OIDC) — vía `default_tags` del provider.
  `AccountFullAccessRole` es gestionado por AWS, no por Terraform, y no lleva estas
  etiquetas.
- El rol de solo-plan (OIDC) **no puede** crear ninguno de los recursos de la lista negra
  de AWS-PLAN.md §1.3, ni ningún recurso en absoluto más allá de `plan`/lectura (§3.2).

### 3.2 Identidad y acceso — login humano y rol de CI

**Dos identidades, no tres** (v1/v2 de este spec diseñaban un usuario IAM + un rol de
administración propio; esa capa no existe en esta cuenta — §4.7):

| Identidad | Quién/qué la usa | Permisos directos | Cómo se protege |
|---|---|---|---|
| Login humano (IAM Identity Center) | El humano, para autenticarse en consola y CLI | Ninguno directo — solo acceso al portal de Identity Center | MFA (TOTP) + passkey (ya configurado, hallazgo §4.7) |
| Rol `AccountFullAccessRole` (gestionado por AWS) | El humano, vía consola o `aws login --profile mp`, para **todo** trabajo real de consola/CLI/Terraform `apply` | Acceso total a la cuenta (equivalente a administrador) | Credenciales temporales emitidas por el login de Identity Center (TTL de sesión — a confirmar y documentar una vez observado, §4.7); bloqueo de región `us-east-2` impuesto por AWS a nivel de cuenta (§3.1) |
| Rol `moneypulse-github-plan` (OIDC) | GitHub Actions, para `terraform plan` | `ReadOnlyAccess` (AWS managed) + `s3:PutObject`/`s3:DeleteObject` **solo** sobre `<bucket>/*.tflock` | *Trust policy* con `aud` + `sub` acotados (§4.3); nunca `apply`. **Sin verificar**: si un `aws_iam_role`/proveedor OIDC "clásico" se puede crear bajo este modelo de cuenta — se comprueba en la tarea 5 de §5, no se asume (§4.7) |

Justificación de usar `AccountFullAccessRole` sin un rol de menor privilegio intermedio,
y de que Claude Code nunca lo use: §4.2 (decisión explícita).

### 3.3 Terraform
- Estado remoto en **S3 con *locking* nativo de S3** (`use_lockfile = true`, sin tabla
  DynamoDB de bloqueo) — AWS-PLAN.md §11. Requiere Terraform ≥ 1.11. Se fija la versión
  mínima en `infra/terraform/bootstrap/versions.tf`.
- El módulo `bootstrap/` **empieza** con backend `local` (único punto de partida posible,
  §4.1) y **termina** la fase con backend `s3`, migrado — ningún módulo se queda en backend
  local al cerrar la fase.
- Ningún recurso de Terraform se crea a mano en consola salvo lo explícitamente marcado en
  `RUNBOOK.md` (y solo porque Terraform no puede hacerlo sin credenciales previas, porque
  el crédito de "Explore AWS" exige el widget de consola, o porque AWS no lo expone como
  recurso gestionable).
- `.terraform.lock.hcl` **se versiona** (fija versiones de providers); `*.tfstate`,
  `*.tfstate.*`, `.terraform/`, `*.tfplan`, `crash.log`, `override.tf`,
  `override.tf.json` **nunca** se versionan (`.gitignore`, tarea 1) — este repo es
  público.

### 3.4 CI
- `.github/workflows/ci.yml` corre en `push` y `pull_request`. Usa el *Gradle wrapper*
  (`./gradlew`) y Testcontainers reales (Kafka + Postgres) — nunca mocks, consistente con
  `CLAUDE.md` Conventions.
- `permissions: contents: read` a nivel de **workflow**; `id-token: write` solo dentro del
  job `terraform-plan` (necesario para el OIDC de ese job únicamente — el resto del
  workflow no lo necesita).
- El job que corre `terraform plan` vía OIDC solo se dispara en `push` a `main` (nunca en
  `pull_request`): es la única forma de que la *trust policy* del rol (§4.3) tenga sentido,
  ya que el claim `sub` de un evento `pull_request` no coincide con `ref:refs/heads/main`.
- Toda Action de terceros se fija por **SHA de commit exacto**, con el tag legible como
  comentario (p. ej. `uses: actions/checkout@<sha-completo> # v4.x.y`) — nunca una
  referencia de tag mutable. El SHA exacto se resuelve al escribir el workflow, no se
  inventa en este spec.
- tflint y checkov son **bloqueantes** (decisión §4.4): el pipeline falla en rojo si hay
  hallazgos no suprimidos. Una excepción puntual se documenta inline con
  `#checkov:skip=<id>:<motivo>` (o el equivalente de tflint), nunca deshabilitando la regla
  globalmente.

---

## 4. Decisiones previas

Decisiones ya tomadas y su porqué, para no re-litigarlas. Las marcadas *(abierta)* se
revisan en la fase indicada.

### 4.1 Bootstrap del estado remoto: migración, no dependencia circular

El argumento original de este spec (v1) decía que el backend remoto no se podía usar para
`bootstrap/` porque "depende del bucket que él mismo crea" — eso es cierto **solo durante
el primer `apply`**, no después. La secuencia real:

1. **Primer `apply` con backend `local`**, ejecutado directamente con `AccountFullAccessRole`
   (`AWS_PROFILE=mp`, §4.2 — no hace falta ningún privilegio temporal previo, a diferencia
   de v1/v2 de este spec): `bootstrap/` crea el bucket S3 (versionado, SSE-S3, bloqueo de
   acceso público), el proveedor OIDC y el rol `moneypulse-github-plan`, con su estado en
   un `.tfstate` local.
2. **Se añade el bloque `backend "s3" { ... use_lockfile = true }`** al propio módulo
   `bootstrap/`, apuntando al bucket que el paso 1 acaba de crear.
3. **`terraform init -migrate-state`**: Terraform copia el estado local al bucket S3 y
   confirma la migración. A partir de aquí, `bootstrap/` **también** vive en el backend
   remoto, igual que cualquier módulo futuro — no es una excepción permanente.
4. El `.tfstate` local resultante del paso 1 se borra del disco (ya está en `.gitignore`,
   nunca estuvo en git) una vez confirmada la migración.

Después del paso 3, el runner de GitHub Actions **sí** tiene acceso al estado de
`bootstrap/` (vía el bucket S3), que es justamente lo que el job `terraform-plan`
necesita para funcionar — corrigiendo el defecto de diseño de la v1, donde ese job no
podía funcionar porque el estado nunca salía de la máquina local.

### 4.2 Acceso humano directo con `AccountFullAccessRole` (sin bootstrap de privilegio)

**Decisión explícita (reemplaza por completo la secuencia de v1/v2 de este §4.2):** el
acceso humano diario, incluyendo todos los `apply` de Terraform, se hace con el rol
`AccountFullAccessRole` ya existente (gestionado por AWS, no creado por este proyecto),
asumido vía `aws login --profile mp` (CLI) o el portal de Identity Center (consola). No
hay usuario IAM, no hay access key, no hay secuencia de "privilegio temporal → rol
permanente" que ejecutar — ese patrón de v1/v2 asumía un modelo clásico de cuenta que esta
cuenta no tiene (§4.7).

- **Por qué acceso total y no un rol de menor privilegio intermedio** (como el
  `moneypulse-admin` de v1/v2, con su propia *deny policy* de región): es un laboratorio
  de **una sola persona**; el riesgo que `moneypulse-admin` mitigaba —una access key o un
  usuario comprometido con permisos amplios— no existe aquí, porque no hay credencial de
  larga vida en absoluto: `aws login` emite credenciales **siempre temporales**, detrás de
  MFA + passkey en el login de Identity Center (§3.2). Añadir un segundo rol de menor
  privilegio encima de eso sería una capa de *least privilege* sin un segundo usuario del
  que protegerse.
- **Alternativa descartada:** un rol de menor privilegio para el trabajo del día a día,
  reservando `AccountFullAccessRole` solo para tareas administrativas puntuales. Se
  descarta por la misma razón — no hay a quién limitarle el acceso en un lab de una
  persona —, pero se **revisa** si el proyecto deja de ser de una sola persona (por
  ejemplo, si se suma un colaborador) o si AWS permite crear roles IAM "clásicos" con
  permisos acotados dentro de este modelo de cuenta (§4.7, sin verificar todavía).
- **Claude Code nunca usa el perfil `mp` ni ejecuta comandos contra AWS** — todo `apply`,
  `aws login` y verificación con credenciales reales lo ejecuta el humano (CLAUDE.md,
  guardrail de ejecución). Esto es, en sí mismo, el control compensatorio: ninguna sesión
  automatizada tiene jamás credenciales de `AccountFullAccessRole`.
- La *deny policy* de región que v1/v2 adjuntaban a `moneypulse-admin` **no se recrea**:
  AWS ya la impone a nivel de cuenta (§3.1, §4.7) — recrearla en Terraform sería
  redundante y, si el mecanismo de bloqueo real no es una *identity/resource policy*
  estándar, podría no tener ningún efecto.

### 4.3 Qué hace CI y qué no hace

**Estado de implementación (actualizado tras el primer `ci.yml` real):** `infra/` todavía
no existe — la cuenta AWS de esta fase no se ha abierto. Por eso `ci.yml` arrancó con solo
los dos jobs que ya tienen con qué correr (`build`, `web`); `lint-infra` y `terraform-plan`
quedan **pendientes explícitamente**, no implementados, hasta que el módulo Terraform
`bootstrap/` exista. Tampoco se inventa su contenido mientras tanto.

**Corrección de diseño:** la versión original de este spec describía `build` como un
único job que corría `./gradlew build` y luego `npm run build` en `apps/web`,
secuencialmente. Se cambia a **dos jobs independientes** (`build` y `web`, sin `needs:`
entre ellos): con un solo job secuencial, si el paso de Gradle falla, el paso de npm nunca
se ejecuta y su resultado queda indefinido en la pestaña Actions — exactamente lo que un
CI debe evitar. Dos jobs en paralelo reportan su estado cada uno por separado.

`ci.yml` tiene, hoy, dos jobs implementados y dos pendientes:

| Job | Estado | Dispara en | Qué hace | Credenciales AWS | `id-token` |
|---|---|---|---|---|---|
| `build` | **implementado** | `push`, `pull_request` a `main` | `./gradlew build --no-daemon` (Testcontainers Kafka+Postgres reales, los 3 módulos) | Ninguna | `read` (default) |
| `web` | **implementado** | `push`, `pull_request` a `main` | `npm ci` + `npm run test` + `npm run build` en `apps/web` | Ninguna | `read` (default) |
| `lint-infra` | **pendiente** | — | tflint + checkov sobre `infra/`, **bloqueante** (§4.4) — se implementa cuando `infra/` exista | Ninguna | `read` (default) |
| `terraform-plan` | **pendiente** | — | Asume `moneypulse-github-plan` vía OIDC; `terraform plan` sobre `infra/terraform/bootstrap` (ya en backend S3, §4.1) — se implementa junto con `lint-infra` | OIDC, sin llaves | `write` (solo este job) |

Añadido en la implementación real, no previsto en la v1 de este spec:
`concurrency: { group: ci-${{ github.ref }}, cancel-in-progress: true }` a nivel de
workflow — una corrida nueva en la misma rama cancela la anterior en curso.

*Trust policy* del rol `moneypulse-github-plan`:
- `token.actions.githubusercontent.com:aud` = `sts.amazonaws.com` **y**
- `token.actions.githubusercontent.com:sub` = `repo:diego1-avendano3/money-pulse:ref:refs/heads/main`

Ambas condiciones juntas (no solo `sub`) — sin el `aud` correcto, el token no es válido
para STS aunque el `sub` coincida. Permisos del rol: `ReadOnlyAccess` (AWS managed) +
una política inline que permite `s3:PutObject`/`s3:DeleteObject` **únicamente** sobre
`arn:aws:s3:::<bucket>/*.tflock` (el *lockfile* que el *native locking* de S3 crea y borra
en cada `plan`, incluso de solo lectura). Ningún job corre `terraform apply` — eso es
responsabilidad exclusiva del humano con `AccountFullAccessRole` (§4.2), y el workflow de
*deploy* con aprobación manual (`deploy-always-on.yml`, AWS-PLAN.md §11) es de una fase
posterior.

### 4.4 tflint/checkov: bloqueantes desde el commit 1

A diferencia de la v1 de este spec (que los dejaba informativos "hasta que `infra/`
creciera"), quedan **bloqueantes desde ya**: la superficie de esta fase (IAM, S3, budgets)
es exactamente donde un hallazgo de seguridad importa más, no menos, por ser pequeña.
Una excepción puntual y justificada se documenta inline (`#checkov:skip=<id>:<motivo>`),
nunca deshabilitando la regla globalmente ni bajando el job a informativo. Cerrada, no se
revisita salvo que un hallazgo bloquee trabajo legítimo de forma repetida.

### 4.5 Budgets y el crédito de "Explore AWS": por qué uno se importa y el otro no

El crédito de hasta USD 20 de "Explore AWS" (AWS-PLAN.md §1.2) **solo se otorga por crear
el recurso desde el widget de la consola**, incluyendo el budget mensual de USD 5 — es una
de las 5 actividades que dan crédito, no una tarea de Terraform (`RUNBOOK.md` §2). Crearlo
con Terraform en vez de con el widget perdería ese crédito. Resolución:

- **Budget mensual USD 5**: se crea a mano en la página Presupuestos de la consola (la
  actividad de crédito igual se acreditó; `RUNBOOK.md` §2.1). Luego se trae
  bajo control de Terraform con un bloque declarativo `import { to = ..., id = ... }`
  (Terraform ≥ 1.5) apuntando al recurso ya existente; `terraform plan` debe mostrar cero
  cambios antes de considerarlo importado correctamente.
- **Zero-spend budget**: no forma parte de las 5 actividades de crédito — lo crea
  Terraform directamente, sin pasar por el widget.

### 4.6 Runbook manual: archivo propio

Las tareas de consola (creación de cuenta, MFA, las actividades de crédito disponibles,
verificación de EKS/MSK/Bedrock, billing preferences, Service Quotas) y la rutina de
cierre de sesión viven en [`docs/aws/RUNBOOK.md`](../docs/aws/RUNBOOK.md), no en este spec
— un documento operativo se actualiza con cada sesión de trabajo contra la cuenta real;
este spec es la fuente de verdad de *qué* debe cumplirse (§6), no el procedimiento paso a
paso.

### 4.7 Hallazgos de identidad del modelo de cuenta real, fuentes y preguntas abiertas

Hallazgos registrados a partir del 2026-12-03, al abrir la cuenta real (creada
2026-11-30, Free plan, ventana de 182 días → ~2027-05-31), y actualizados conforme se
ejecuta el bootstrap de Terraform contra la cuenta real (última actualización:
2026-12-07). Cada afirmación lleva su fuente y su fecha; donde no hay fuente oficial, se
marca explícitamente — no se adivina (CLAUDE.md, "Flag when something in the spec is
ambiguous instead of guessing").

| Hallazgo | Fuente | Confianza |
|---|---|---|
| Login vía portal de IAM Identity Center gestionado por AWS (`https://d-9067642ac7.awsapps.com/start`), MFA TOTP + passkey, sin usuario IAM ni access keys | Observación directa en esta cuenta | Empírico — verificado en esta cuenta |
| Consola usa `AccountFullAccessRole`, *trust policy* confía en el servicio `account-access`; hay roles AWS-managed confiados a la cuenta `247011206409` | Observación directa (consola IAM de esta cuenta) | Empírico — no se pudo confirmar en doc oficial qué es la cuenta `247011206409` (ver pregunta abierta 3) |
| `aws configure sso` falla con `ForbiddenException` ("user not authorized for this Identity Center instance"); `aws login --profile mp` funciona y da credenciales temporales de `AccountFullAccessRole` en `us-east-2` | Observación directa (CLI de esta cuenta) | Empírico |
| Región de origen fija `us-east-2`; mensaje de la CLI: "the home region for this account is us-east-2. Regional services outside the home region are denied" | Observación directa (CLI de esta cuenta) | Empírico — no se encontró esta frase exacta en documentación pública de AWS |
| El feature "account access manager" existe en IAM, pero según [la guía de AWS](https://docs.aws.amazon.com/IAM/latest/UserGuide/account-access-manager-getting-started.html) requiere una Organization y una instancia *organization* de IAM Identity Center ya habilitadas a mano, y una URL de portal con formato `https://[Tenant-ID].account-access.[Region].app.aws` — **no coincide** con la URL `awsapps.com/start` ni con el flujo de esta cuenta | [docs.aws.amazon.com — Getting started with account access manager](https://docs.aws.amazon.com/IAM/latest/UserGuide/account-access-manager-getting-started.html) | Documentado, pero **descarta** esta hipótesis como explicación completa de lo observado |
| AWS lanzó el 16-sep-2026 un nuevo flujo de alta de cuentas donde "accounts live in projects" y se fija un límite de gasto mensual — coincide con "Proyectos"/"Equipo" visto en consola, pero el artículo no detalla el mecanismo de login ni la región de origen | [builder.aws.com — The $0 AWS account in 2026](https://builder.aws.com/content/3Kkt4kNiDSUnO3n6db2weSNubzE/the-dollar0-aws-account-in-2026-free-plan-credits-guardrails) (artículo de comunidad, no documentación oficial de AWS) | Débil — coincide parcialmente, no confirma el mecanismo completo |
| Un perfil de inferencia geográfico `us.anthropic.*` invocado desde `us-east-2` puede enrutar a `us-east-1`, `us-east-2` o `us-west-2`; si el bloqueo de región de esta cuenta funciona como una *SCP* de Control Tower, un enrutamiento a un destino no permitido puede fallar (caso documentado por AWS para SCPs que no permiten todos los destinos) | [docs.aws.amazon.com — Supported Regions and models for inference profiles](https://docs.aws.amazon.com/bedrock/latest/userguide/inference-profiles-support.html); [docs.aws.amazon.com — Geographic cross-Region inference](https://docs.aws.amazon.com/bedrock/latest/userguide/geographic-cross-region-inference.html) | Documentado para el mecanismo general; **no verificado** si el bloqueo de esta cuenta es ese mismo mecanismo (AWS-PLAN.md §3) |
| Claude Haiku 4.5 es invocable **in-region** en `us-east-2` vía el endpoint `bedrock-mantle` con el ID directo `anthropic.claude-haiku-4-5` (sin perfil de inferencia); Amazon Nova Pro **no** lo es (solo vía perfil geográfico) | [docs.aws.amazon.com — Claude Haiku 4.5 model card](https://docs.aws.amazon.com/bedrock/latest/userguide/model-card-anthropic-claude-haiku-4-5.md); [docs.aws.amazon.com — Amazon Nova Pro model card](https://docs.aws.amazon.com/bedrock/latest/userguide/model-card-amazon-nova-pro.md) | Documentado — pendiente de probar en la cuenta real (Fase 2–3, no esta fase) |
| ACM exige el certificado en `us-east-1` para CloudFront, siempre, independientemente de la región de origen de la cuenta | [docs.aws.amazon.com — Requirements for using SSL/TLS certificates with CloudFront](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/cnames-and-https-requirements.html) | Verificado en documentación oficial; **no verificado** si el bloqueo de región de esta cuenta permite solicitar el certificado en `us-east-1` (AWS-PLAN.md §4.4) |
| **Corrección (2026-12-07) de un hallazgo anterior de esta tabla:** las actividades de crédito de "Explore AWS" **sí funcionan** en esta cuenta — no se encontró un widget único con las 5 actividades listadas, pero crear el budget de USD 5 (`RUNBOOK.md` §2.1) acreditó **+USD 20** (saldo: USD 100 → USD 120). Lo que se marcó "no disponible" en la revisión anterior era solo la *ausencia del widget*, no la ausencia del crédito — no se vuelve a adivinar: las actividades restantes (EC2, RDS, Lambda, Bedrock playground) se prueban cada una desde su propio servicio, no se marcan pendientes ni descartadas por adelantado | Observación directa en consola (Billing → Free Tier), 2026-12-07 | Empírico — corrige la entrada anterior de `docs/aws/RUNBOOK.md` §2 y `docs/aws/AWS-PLAN.md` §1.2 |
| **(2026-12-07) Pregunta abierta 1 RESUELTA:** sí se pueden crear roles IAM y proveedores OIDC "clásicos" bajo este modelo de cuenta — el primer `terraform apply` de `infra/terraform/bootstrap` (tarea 4+5 de §5) creó **11 recursos** en `us-east-2`, incluido el bucket `moneypulse-tfstate-2075fe5e` y el rol `moneypulse-github-plan` con su proveedor OIDC, sin ninguna restricción del modelo de cuenta | `terraform apply` real contra la cuenta, 2026-12-07 | Empírico — resuelve la pregunta abierta 1 de esta sección |
| Un `terraform plan`/`apply` puede fallar con `"No valid credential sources found"` (el provider AWS busca credenciales de EC2 IMDS) en una terminal donde `aws login --profile mp` no se corrió recién; en una terminal con el login recién hecho, funciona sin pasos extra. **Causa raíz no confirmada** — candidatas: vencimiento de sesión (pregunta abierta 4) o que el provider no refresca sola la credencial de `aws login` dentro de una terminal ya abierta. Procedimiento: correr `aws login --profile mp` antes de cada sesión de Terraform | Observación directa, 2026-12-07 (`docs/aws/RUNBOOK.md` §1.5) | Empírico — causa raíz pendiente |
| En PowerShell, un argumento de Terraform con `=` dentro (p. ej. `-out=bootstrap.tfplan`) necesita comillas para no romperse: `terraform plan "-out=bootstrap.tfplan"` | Observación directa, 2026-12-07 | Empírico |

**Preguntas abiertas (no se resuelven adivinando — se verifican antes de construir sobre
ellas):**
1. ~~¿Se puede crear un `aws_iam_role` / proveedor OIDC "clásico" bajo este modelo de
   cuenta?~~ **RESUELTA (2026-12-07): sí** — ver fila de la tabla arriba.
2. ¿El bloqueo de región de esta cuenta es una *SCP* (afecta el enrutamiento interno de
   Bedrock) o un mecanismo distinto? Relevante para Fase 2–3, no bloquea esta fase.
3. ¿Qué es exactamente la cuenta `247011206409`, y es esta cuenta una "Management
   account" de una Organization real? Se pide confirmación a soporte (`RUNBOOK.md` §1,
   nuevo paso).
4. ¿Cuál es la duración de sesión de `aws login`? Se documenta aquí una vez observada, no
   se inventa un número.
5. ¿Existe una contraseña de root recuperable por el correo de la cuenta, y debe
   protegerse con MFA propio además del MFA de Identity Center? Se trata en
   `RUNBOOK.md` §1 — sin fijar ni recuperar la contraseña hasta que soporte confirme el
   modelo (control compensatorio mientras tanto: verificación en dos pasos fuerte en el
   Gmail de recuperación de la cuenta).

---

## 5. Desglose de tareas

Atómicas y ordenadas por dependencia. Cada una ≈ un commit (conventional), salvo las tareas
de `RUNBOOK.md` (consola, sin commit de código — se marcan con checkbox en ese archivo).

1. **`docs: AWS day-1 and session-close runbook`** — `docs/aws/RUNBOOK.md` con las tareas
   de §4.6, enlazado desde este spec.
2. **`chore(repo): add Terraform .gitignore`** — ignora `*.tfstate`, `*.tfstate.*`,
   `.terraform/`, `*.tfplan`, `crash.log`, `override.tf`, `override.tf.json`; **no**
   ignora `.terraform.lock.hcl` (§3.3).
3. **`chore(infra): scaffold Terraform bootstrap module`** — `infra/terraform/bootstrap/`
   con provider AWS pinned, versión mínima de Terraform, `default_tags`
   (`project`/`env`/`owner`/`ttl`, con `ttl=none` para los recursos permanentes de este
   módulo), backend `local` inicial.
4. **`feat(infra): S3 state bucket with native locking`** — bucket versionado, SSE-S3,
   bloqueo de acceso público, bucket policy deny-HTTP. Se aplica con backend local,
   directamente con `AccountFullAccessRole` (`AWS_PROFILE=mp`) — sin bootstrap de
   privilegio previo (§4.2).
5. **`feat(infra): GitHub OIDC plan-only role`** — `moneypulse-github-plan` (OIDC, *trust
   policy* `aud`+`sub`, `ReadOnlyAccess` + `s3:PutObject`/`DeleteObject` solo sobre
   `*.tflock`). Mismo `apply` que la tarea 4 o inmediatamente después, todavía con backend
   local. **Primera prueba de la pregunta abierta 1 de §4.7**: si este `apply` falla por
   restricciones del modelo de cuenta, se documenta aquí y se revisa el diseño antes de
   seguir — no se asume que funcionará.
6. **`chore(infra): migrate bootstrap state to S3 backend`** — añade el bloque
   `backend "s3" { use_lockfile = true, ... }`; `terraform init -migrate-state`; confirma
   que el `.tfstate` ya vive en el bucket (§4.1) y borra el local. No requiere ningún paso
   de `RUNBOOK.md` después (a diferencia de v1/v2: no hay `diego-admin` del que quitar
   permisos).
7. **`feat(infra): cost budgets`** — `aws_budgets_budget` para el Zero-spend budget
   (directo); bloque `import` para el budget de USD 5 creado a mano (`RUNBOOK.md` §2.1,
   decisión §4.5). Sin *deny policy* de región que aplicar — ya la impone AWS a nivel de
   cuenta (§3.1, §4.2).
8. **`ci: workflow for build, blocking infra lint and OIDC terraform plan`** — **hecha
   parcialmente**: `.github/workflows/ci.yml` con los jobs `build` y `web` de §4.3,
   `permissions: contents: read` a nivel de workflow, `concurrency` por rama, Actions de
   terceros fijadas por SHA exacto con el tag como comentario. Los jobs `lint-infra`
   (tflint/checkov bloqueantes) y `terraform-plan` (OIDC) quedan **pendientes** — se
   añaden al mismo archivo cuando `infra/terraform/bootstrap` exista (tareas 3–7 de este
   mismo desglose), sin reabrir esta tarea como un todo.
9. **`docs: phase 0.5 runbook results and quota findings`** — marca los checkboxes de
   `docs/aws/RUNBOOK.md` como completados y rellena la tabla de hallazgos de este spec
   (§6), sin exponer secretos, access keys ni el ID de cuenta completo.

---

## 6. Criterios de verificación

Compuerta ejecutable. La fase está terminada cuando **todos** pasan.

| # | Criterio | Comando / comprobación |
|---|---|---|
| V1 | La cuenta es Free plan, con MFA + passkey en el login de IAM Identity Center y verificación en dos pasos fuerte en el Gmail de recuperación de la cuenta (root). | Billing console → "Free plan"; Identity Center → MFA/passkey activos; Gmail de la cuenta → 2FA con app/passkey activo. |
| V2 | Una llamada a cualquier servicio en una región distinta de `us-east-2` es denegada, con `AccountFullAccessRole` ya asumido vía `aws login`. | `aws login --profile mp` seguido de `aws ec2 describe-instances --profile mp --region us-west-2` → denegado explícitamente por el bloqueo de región de la cuenta (§3.1, §4.7). |
| V3 | No existe ningún usuario IAM ni access key de larga vida en la cuenta — el único camino de acceso humano es Identity Center → `AccountFullAccessRole`. | `aws iam list-users --profile mp` → lista vacía; `aws iam list-access-keys` no aplica (no hay usuario al que consultar). |
| V4 | El Zero-spend budget y el budget mensual de USD 5 existen, con alertas, y el segundo está bajo Terraform. | `aws budgets describe-budgets --account-id <id>` muestra ambos con *notification thresholds* 50/80/100 %; `terraform -chdir=infra/terraform/bootstrap plan` tras el `import` de la tarea 7 muestra cero cambios sobre el recurso del budget de USD 5. |
| V5 | Cost Anomaly Detection y las alertas de Free Tier están activas. | `aws ce get-anomaly-monitors` devuelve ≥1 monitor activo; Billing preferences muestra "Receive Free Tier Usage Alerts" habilitado. |
| V6 | El estado de Terraform vive **en S3**, no local, y el *locking* nativo funciona. | `terraform -chdir=infra/terraform/bootstrap state list` devuelve los recursos (prueba de que el backend remoto es el real, no uno local); durante un `terraform plan` en curso, `aws s3 ls s3://<bucket>/` muestra un objeto `*.tflock` que desaparece al terminar. |
| V7 | `terraform plan` corre desde GitHub Actions **sin llaves de acceso de larga vida**. | **No verificable todavía** — el job `terraform-plan` no existe hasta que `infra/terraform/bootstrap` exista (§4.3). |
| V8 | CI corre en cada push y en cada PR. | Un commit a `main` y un PR de prueba disparan `ci.yml`; el job `build` corre Gradle (con Testcontainers, los 3 módulos) y el job `web` corre `npm run test` + build de `apps/web`; ambos en verde, de forma independiente, en los dos disparadores. |
| V9 | tflint/checkov **bloquean** el pipeline si hay hallazgos no suprimidos explícitamente. | **No verificable todavía** — el job `lint-infra` no existe hasta que `infra/` exista (§4.3). |
| V10 | Todo recurso de Terraform creado lleva las etiquetas obligatorias, incluyendo `ttl=none` en los permanentes. | `aws resourcegroupstaggingapi get-resources --tag-filters Key=project,Values=moneypulse` **y** `aws iam list-role-tags --role-name moneypulse-github-plan` muestran `project`, `owner`, `env` y `ttl=none`. `AccountFullAccessRole` no se evalúa aquí — no es un recurso de Terraform (§3.1). |
| V11 | El rol `moneypulse-github-plan` no puede hacer `apply` ni tocar recursos de la lista negra. | `aws iam list-attached-role-policies --role-name moneypulse-github-plan` → `ReadOnlyAccess`; `aws iam get-role-policy --role-name moneypulse-github-plan --policy-name <inline>` → el documento JSON solo permite `s3:PutObject`/`DeleteObject` sobre `arn:aws:s3:::<bucket>/*.tflock`, nada más de escritura. |
| V12 | Cuotas de entrada quedan registradas. | Este spec (tabla abajo) contiene el valor numérico de la cuota de concurrencia de Lambda y del *throttle* de cuenta de API Gateway. |
| V13 | Disponibilidad de EKS/MSK/Bedrock queda registrada, sin haber intentado crear un clúster. | Este spec (tabla abajo) registra, para cada uno, lo que Billing → Free Tier mostró (nunca el resultado de un asistente de creación avanzado); y si el acceso a modelos de Bedrock quedó habilitado. |

### Tabla de hallazgos (se rellena en la tarea 9 — vacía hasta entonces)

| Dato | Valor | Fecha |
|---|---|---|
| Cuota de concurrencia de Lambda (cuenta nueva) | *(pendiente)* | *(pendiente)* |
| *Account-level throttle* de API Gateway | *(pendiente)* | *(pendiente)* |
| EKS listado como elegible en Billing → Free Tier | *(pendiente)* | *(pendiente)* |
| MSK listado como elegible en Billing → Free Tier | *(pendiente)* | *(pendiente)* |
| Bedrock — modelo económico con acceso habilitado | *(pendiente)* | *(pendiente)* |

---

## 7. Notas de trazabilidad de decisiones abiertas hacia fases futuras

| Decisión | Estado | Se revisa en |
|---|---|---|
| §4.1 Migración de `bootstrap/` a backend S3 (sin excepción permanente) | **elegida** | — |
| §4.2 Acceso humano directo con `AccountFullAccessRole`, sin bootstrap de privilegio ni rol propio de menor privilegio | **elegida** | Si el proyecto deja de ser de una sola persona, o si §4.7 pregunta 1 muestra que sí se pueden crear roles IAM acotados en este modelo |
| §4.3 CI nunca hace `apply`, solo `plan`; permisos mínimos por job | **elegida** | Fase 1 (nace `deploy-always-on.yml`) |
| §4.4 tflint/checkov bloqueantes desde el commit 1 | **elegida (cerrada)** | — |
| §4.5 Budget de USD 5 importado, Zero-spend creado por Terraform | **elegida** | — |
| §4.7 Preguntas abiertas (rol OIDC bajo este modelo, mecanismo del bloqueo de región, identidad de la cuenta `247011206409`, TTL de `aws login`, root) | pendiente de verificar | Tarea 5 de §5 (rol OIDC); ticket de soporte (`RUNBOOK.md` §1); Fase 2–3 (Bedrock) |
| §6 Cuotas Lambda/API Gateway y disponibilidad EKS/MSK/Bedrock | pendiente de medir | AWS-PLAN.md §14 A1, A6 |
