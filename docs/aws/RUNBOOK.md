# Runbook — Fase 0.5: cuenta AWS y cierre de sesión

> Tareas de consola, no automatizables por Terraform (o que no vale la pena modelar para un
> uso único), más la rutina de cierre de cada sesión de trabajo en AWS. Referenciado desde
> `specs/phase-0.5.md` §4 y §6 — el spec conserva solo los criterios de verificación; este
> documento es el procedimiento. Marca cada checkbox al completarla y registra la evidencia
> mínima necesaria en la tabla de hallazgos de `specs/phase-0.5.md` §6 — **nunca** un
> secreto, access key o ID de cuenta completo en texto plano (este repo es público).

## 1. Cuenta y acceso humano (prerequisito estricto de todo lo demás)

> Esta cuenta no sigue el modelo clásico que asumían v1/v2 de este runbook (usuario IAM
> `diego-admin` + rol de administración propio): nace con AWS-managed IAM Identity Center
> y sin usuario IAM posible. Ver `specs/phase-0.5.md` §4.7 para las fuentes de cada
> hallazgo.

- [x] **1.1 Cuenta AWS creada** (30-nov-2026) en **Free plan**. Login humano único vía el
  portal de IAM Identity Center gestionado por AWS (`https://d-9067642ac7.awsapps.com/start`),
  con MFA (TOTP) + passkey ya configurados — no existe usuario IAM ni access key en esta
  cuenta. Acceso a todo trabajo real (consola, CLI, Terraform `apply`) vía el rol
  `AccountFullAccessRole` ya existente, asumido con `aws login --profile mp` o desde el
  portal — nunca con un usuario IAM propio, porque no lo hay (`specs/phase-0.5.md` §4.2).
- [ ] **1.2 Root — control compensatorio, sin tocar la contraseña todavía.** La página
  clásica de sign-in ofrece "Root user" con el correo de la cuenta; "IAM → Administración
  del acceso raíz" solo expone dos acciones delegables (borrar política de bucket S3 / de
  cola SQS). **No recuperar ni fijar la contraseña de root** hasta que el ticket de 1.3
  confirme el modelo de esta cuenta. Control compensatorio mientras tanto: verificar que
  el Gmail de recuperación de la cuenta tiene **verificación en dos pasos fuerte** (app de
  autenticación o passkey — no solo SMS), porque es la única puerta de entrada a un root
  recuperable por correo y se protege como si root ya tuviera contraseña.
- [x] **1.3 Ticket de soporte abierto** (plan Basic, gratis) pidiendo a AWS que confirme:
  (a) qué es esta cuenta — ¿"Management account" de una Organization real, o parte de un
  nuevo flujo de alta de cuentas (AWS cambió el alta el 16-sep-2026, según
  [builder.aws.com](https://builder.aws.com/content/3Kkt4kNiDSUnO3n6db2weSNubzE/the-dollar0-aws-account-in-2026-free-plan-credits-guardrails),
  fuente de comunidad, no oficial)?; (b) qué es la cuenta `247011206409` que aparece en
  los roles AWS-managed confiados; (c) si tocar "Proyectos"/"Equipo" en la consola
  arriesga el Free plan; (d) si existe una contraseña de root recuperable y si conviene
  fijarla y protegerla con MFA propio.
  **Caso `179665903000369`**, enviado 2026-12-07 — Cuenta y facturación → Account,
  gravedad "pregunta general", SLA de respuesta ≤ 24 h, idioma español (beta), contactos:
  correo de la cuenta + correo personal. **Estado: abierto, pendiente de respuesta.**
  Registrar la respuesta en `specs/phase-0.5.md` §4.7 con la fuente (el ticket), no una
  suposición.
- [ ] **1.4 Documentar la duración de sesión de `aws login --profile mp`** la primera vez
  que expire, en `specs/phase-0.5.md` §4.7 — no se asume un número de horas sin haberlo
  observado.
- [x] **1.5 Credenciales de Terraform con `aws login` — procedimiento, causa raíz no
  confirmada.** Un `terraform plan` falló con `"No valid credential sources found"` (el
  provider AWS buscaba credenciales de EC2 IMDS) en una sesión de terminal más antigua; en
  una terminal donde se acababa de correr `aws login --profile mp`, `plan` y `apply`
  funcionaron sin ningún paso extra. **Causa raíz no confirmada** — candidatas sin
  descartar: vencimiento de la sesión de `aws login` (ver 1.4), o que el provider AWS de
  Terraform no refresca sola la credencial de `aws login` dentro de una terminal ya abierta.
  **Procedimiento documentado mientras tanto:** correr `aws login --profile mp` justo antes
  de cada sesión de Terraform (cada `init`/`plan`/`apply`), no solo una vez al día.
  **Alternativa sin probar todavía, si vuelve a fallar:**
  `aws configure export-credentials --profile mp --format powershell | Invoke-Expression`
  (exporta la credencial vigente del perfil a variables de entorno de la sesión de
  PowerShell actual, en vez de depender de que el provider la relea del perfil).

## 2. Créditos y actividades de "Explore AWS"

- [x] **2.1 Budget mensual de USD 5 creado desde la página Presupuestos de la consola**
  (la actividad de crédito igual se acreditó; `moneypulse-monthly-5usd`),
  con alertas real 50/85/100 % y previsto 100 %, dos correos verificados (requisito de
  AWS vigente desde 30-sep-2026). El *Zero-spend budget* es independiente de este crédito
  y **sí** lo crea Terraform directamente, sin pasar por el widget. Pendiente: importarlo
  al estado (`specs/phase-0.5.md` §4.5, tarea 7). **Las actividades de crédito sí
  funcionan**: esta actividad acreditó **+USD 20** (verificado en consola el 2026-12-07 —
  el saldo pasó de USD 100 a USD 120; quedan 176 días de plan gratuito). Corrige un
  hallazgo anterior de este runbook que las daba por no disponibles en este modelo de
  cuenta.
- [ ] **2.2–2.5 EC2 / RDS / Lambda / Bedrock playground — pendientes.** La lista de
  actividades de "Explore AWS" no se localizó como un widget único en la consola, pero
  dado que 2.1 sí acreditó, se prueba cada una **desde el propio servicio** (EC2, RDS,
  Lambda, Bedrock) en vez de buscar un widget central — no se asume que no estén
  disponibles.

## 3. Disponibilidad de EKS, MSK y Bedrock en este Free plan

> ⚠️ **Nunca hacer clic en "Create"/"Launch" de un clúster EKS o MSK en este paso.** El
> objetivo es solo verificar elegibilidad, no crear un clúster — eso es Fase 7, y un
> clúster EKS cobra el control plane por hora desde el minuto en que existe.

- [ ] **3.1** En **Billing → Free Tier** (la lista de servicios/beneficios elegibles bajo
  este Free plan), revisar si EKS y MSK aparecen listados. **No** usar el asistente de
  creación como forma de comprobarlo. Si la consola no lo deja claro, abrir un ticket de
  soporte (plan Basic, gratis) en vez de arrancar la creación para "ver si deja".
- [ ] **3.2** Verificar **acceso a modelos de Bedrock** ("Model access" en la consola de
  Bedrock) para al menos un modelo económico. Según la documentación oficial de AWS,
  **Claude Haiku 4.5 es invocable in-region en `us-east-2`** vía el endpoint
  `bedrock-mantle` con el ID directo `anthropic.claude-haiku-4-5` (sin perfil de
  inferencia) —
  [model card de Claude Haiku 4.5](https://docs.aws.amazon.com/bedrock/latest/userguide/model-card-anthropic-claude-haiku-4-5.md).
  **Amazon Nova Pro no** es invocable in-region en `us-east-2`, solo vía perfil geográfico
  —
  [model card de Nova Pro](https://docs.aws.amazon.com/bedrock/latest/userguide/model-card-amazon-nova-pro.md).
  No se verificó Nova Micro; no se adivina su disponibilidad in-region. Esto solo es
  seguro de comprobar sin costo, a diferencia de EKS/MSK. *Si la página "Model access" ya
  no existe (Bedrock la fue retirando progresivamente): el acceso se habilita solo con la
  **primera invocación** al modelo, y los modelos de Anthropic en Bedrock pueden pedir
  rellenar un **formulario de caso de uso** una sola vez antes de responder. Registrar en
  §3.3 si apareció ese formulario y si quedó resuelto.*
- [ ] **3.3** Registrar los tres resultados en `specs/phase-0.5.md` §6.

## 4. Billing preferences y Service Quotas

- [ ] **4.1** Billing preferences: activar alertas de Free Tier por email.
- [ ] **4.2** Activar **Cost Anomaly Detection** (gratis).
- [ ] **4.3** Service Quotas: anotar la cuota de **concurrencia de Lambda** y el
  *account-level throttle* de API Gateway. Registrar en `specs/phase-0.5.md` §6.

---

## Rutina de cierre de cada sesión de trabajo en AWS

Adaptado de `docs/aws/AWS-PLAN.md` §1.5 — válido desde esta fase, aunque algunos pasos solo
tienen efecto una vez que existan labs o RDS.

```bash
terraform -chdir=infra/terraform/labs/eks destroy -auto-approve      # solo si hubo lab (Fase 7+; no aplica aún)
aws rds stop-db-instance --db-instance-identifier moneypulse-ledger  # solo si RDS existe (Fase 1+; no aplica aún) — se re-enciende sola a los 7 días ⚠️
aws resourcegroupstaggingapi get-resources --tag-filters Key=env,Values=lab --query 'ResourceTagMappingList[].ResourceARN'
```

**En esta fase (0.5), sin RDS ni labs todavía**, lo que sí aplica en cada sesión:

1. Correr el tercer comando de arriba (`get-resources` con `env=lab`) — debe devolver
   vacío; cualquier resultado es un recurso huérfano de una prueba manual de la §2.
2. Revisar el *Billing dashboard* (AWS-PLAN.md §1.4): si se pasa de USD 15/mes, parar y
   revisar antes de seguir.
3. Confirmar que ninguna de las actividades 2.2–2.4 de este runbook quedó sin borrar.

La Lambda `janitor` + EventBridge Scheduler que automatizan esta rutina (apagar RDS fuera
de horario, alertar sobre recursos `env=lab` con `ttl` vencido) entran en **Fase 1**, junto
con RDS — no existen todavía (`specs/phase-0.5.md` §2). Hasta entonces, esta rutina es
manual, y se repite al final de cada sesión de trabajo contra la cuenta AWS.
