# Where the installation's database is. By default it is the control plane's own PostgreSQL on its
# machine, archived to a bucket and handed over at every release (database_bucket.tf). Instead, its
# owner may run it: an Aurora PostgreSQL Serverless v2 cluster this module makes (aurora), or a
# cluster the account already has (existing). The control plane is then told database.external
# (spin-stack/spin#2916): it signs in as the cluster's user, with the password Secrets Manager
# keeps, over TLS checked against the RDS CA bundle, and runs no PostgreSQL, no archive and no
# handover of its own. Backups and failover are the cluster's.
#
# The archive's and the handover's buckets are made whatever the mode: an installation moved off
# its own database keeps that database's archive until it is removed (decommission), and a bucket
# under Object Lock would refuse its own destroy anyway. A change of mode is a new, empty database:
# nothing copies one into the other.

variable "database_mode" {
  description = "Who runs the installation's database: embedded, the control plane's own PostgreSQL on its machine, archived to its bucket; aurora, an Aurora PostgreSQL Serverless v2 cluster this module makes, a writer and a reader in two zones; or existing, a PostgreSQL the account already runs (existing_database_*). A change of mode is a new, empty database."
  type        = string
  default     = "embedded"
  nullable    = false
  validation {
    condition     = contains(["embedded", "aurora", "existing"], var.database_mode)
    error_message = "database_mode is embedded, aurora or existing."
  }
}

variable "database_name" {
  description = "The database the control plane uses on a cluster its owner runs (database_mode aurora or existing): made by this module on an Aurora cluster of its own."
  type        = string
  default     = "spin"
  nullable    = false
  validation {
    condition     = can(regex("^[a-z][a-z0-9_]{0,62}$", var.database_name))
    error_message = "database_name is a PostgreSQL name: a lowercase letter, then up to 62 lowercase letters, digits and underscores."
  }
}

variable "database_user" {
  description = "Who the control plane signs in as on a cluster its owner runs: on an Aurora cluster of this module's, its master user, whose password RDS keeps in Secrets Manager and rotates."
  type        = string
  default     = "spin"
  nullable    = false
  # rdsadmin and postgres are RDS's own; a name beginning pg_ is PostgreSQL's.
  validation {
    condition     = can(regex("^[a-z][a-z0-9_]{0,62}$", var.database_user)) && !contains(["rdsadmin", "postgres"], var.database_user) && !startswith(var.database_user, "pg_")
    error_message = "database_user is a PostgreSQL name - a lowercase letter, then up to 62 lowercase letters, digits and underscores - and not rdsadmin, postgres or pg_*."
  }
}

variable "database_min_acu" {
  description = "The least an Aurora cluster of this module's (database_mode aurora) scales each instance down to, in Aurora capacity units of about 2 GiB each."
  type        = number
  default     = 0.5
  nullable    = false
  # Not 0: a cluster that pauses is one the control plane, which always holds a connection, wakes
  # at once, and its first connection waits for the resume.
  validation {
    condition     = var.database_min_acu >= 0.5 && var.database_min_acu <= 256
    error_message = "database_min_acu is 0.5 to 256."
  }
}

variable "database_max_acu" {
  description = "The most an Aurora cluster of this module's (database_mode aurora) scales each instance up to, in Aurora capacity units. Aurora sizes max_connections by it."
  type        = number
  default     = 4
  nullable    = false
  # Aurora PostgreSQL's max_connections is LEAST(DBInstanceClassMemory/9531392, 5000) of the memory
  # at the maximum capacity: near 200 at 1 ACU, against the 40 connections at most of the two
  # control planes an update runs side by side (spin's database.max_conns is 20 at most).
  validation {
    condition     = var.database_max_acu >= 1 && var.database_max_acu <= 256 && var.database_max_acu >= var.database_min_acu
    error_message = "database_max_acu is 1 to 256, and no less than database_min_acu."
  }
}

variable "existing_database_endpoint" {
  description = "With database_mode existing, the writer's host:port. The cluster's server certificate is checked against the region's RDS CA bundle."
  type        = string
  default     = ""
  nullable    = false
  validation {
    condition     = var.database_mode != "existing" || can(regex("^[A-Za-z0-9.-]+:[0-9]{1,5}$", var.existing_database_endpoint))
    error_message = "With database_mode existing, existing_database_endpoint is the writer's host:port."
  }
}

variable "existing_database_secret_name" {
  description = "With database_mode existing, the name of the Secrets Manager secret in this account and region that holds database_user's password, as a JSON object whose password is it (the shape RDS keeps a master user's in)."
  type        = string
  default     = ""
  nullable    = false
  validation {
    condition     = var.database_mode != "existing" || var.existing_database_secret_name != ""
    error_message = "With database_mode existing, existing_database_secret_name names the secret holding database_user's password."
  }
}

variable "existing_database_cidrs" {
  description = "With database_mode existing, the networks the cluster's writer is in, which the control plane is let reach on its port: the VPC this module makes reaches it only through a peering or a transit gateway its owner adds."
  type        = list(string)
  default     = []
  nullable    = false
  validation {
    condition     = var.database_mode != "existing" || length(var.existing_database_cidrs) > 0
    error_message = "With database_mode existing, existing_database_cidrs lists the networks the cluster's writer is in."
  }
}

locals {
  external_database = var.database_mode != "embedded"
  aurora            = var.database_mode == "aurora"
  existing          = var.database_mode == "existing"

  # Aurora PostgreSQL's major release, spin's PostgreSQL's: the minor is RDS's default and moves
  # with auto_minor_version_upgrade.
  aurora_major = "18"

  # The database, as the control plane reaches it and the outputs say it; null when it is its own.
  # The secret's name is what the parameter store's reference to it takes: a secret's ARN is its
  # name and a dash with six characters Secrets Manager adds.
  database = local.external_database ? {
    host        = local.aurora ? aws_rds_cluster.database[0].endpoint : split(":", var.existing_database_endpoint)[0]
    port        = local.aurora ? aws_rds_cluster.database[0].port : tonumber(split(":", var.existing_database_endpoint)[1])
    name        = var.database_name
    user        = var.database_user
    secret_arn  = local.aurora ? aws_rds_cluster.database[0].master_user_secret[0].secret_arn : data.aws_secretsmanager_secret.existing[0].arn
    secret_name = local.aurora ? regex("secret:(.+)-[A-Za-z0-9]{6}$", aws_rds_cluster.database[0].master_user_secret[0].secret_arn)[0] : var.existing_database_secret_name
    # The key the secret is encrypted under, which the control plane decrypts it with through
    # Secrets Manager; null for the account's aws/secretsmanager, which opens to any reader of it.
    secret_key = local.aurora ? aws_kms_key.database[0].arn : one(data.aws_kms_key.existing_secret[*].arn)
    ca_key     = "rds-ca.pem"
  } : null

  # The password as spin reads it, through the parameter store's reference to the secret: read for
  # every connection, so RDS's rotation of it needs no restart.
  database_secret_parameter = local.external_database ? "/aws/reference/secretsmanager/${local.database.secret_name}" : null

  # Where RDS publishes a region's CA bundle - its RSA2048, RSA4096 and ECC384 roots, no P-256 - by
  # partition.
  rds_truststore = {
    aws          = "https://truststore.pki.rds.amazonaws.com/${local.region}/${local.region}-bundle.pem"
    "aws-us-gov" = "https://truststore.pki.${local.region}.rds.amazonaws.com/${local.region}/${local.region}-bundle.pem"
    "aws-cn"     = "https://rds-truststore.s3.${local.region}.amazonaws.com.cn/${local.region}/${local.region}-bundle.pem"
  }
}

# The region's RDS CA bundle, read at every plan, so the roots RDS adds reach the control plane with
# the next apply. Beside the documents (documents_bucket.tf), where nothing but an apply writes.
data "http" "rds_ca" {
  count = local.external_database ? 1 : 0
  url   = local.rds_truststore[data.aws_partition.current.partition]
  lifecycle {
    postcondition {
      condition     = self.status_code == 200 && startswith(trimspace(self.response_body), "-----BEGIN CERTIFICATE-----")
      error_message = "The region's RDS CA bundle is not a PEM at ${self.url}."
    }
  }
}

resource "aws_s3_object" "database_ca" {
  count        = local.external_database ? 1 : 0
  bucket       = aws_s3_bucket.documents.id
  key          = local.database.ca_key
  content      = data.http.rds_ca[0].response_body
  content_type = "application/x-pem-file"
  tags         = local.tags
  depends_on   = [aws_s3_bucket_policy.documents, aws_s3_bucket_versioning.documents]
}

# An existing cluster's secret, and the key it is under when that is a key of the account's own.
data "aws_secretsmanager_secret" "existing" {
  count = local.existing ? 1 : 0
  name  = var.existing_database_secret_name
}

data "aws_kms_key" "existing_secret" {
  count  = local.existing && try(data.aws_secretsmanager_secret.existing[0].kms_key_id, "") != "" ? 1 : 0
  key_id = data.aws_secretsmanager_secret.existing[0].kms_key_id
}

# An existing cluster is reached on its port in the networks it is in, and nowhere else.
resource "aws_vpc_security_group_egress_rule" "controlplane_to_existing_database" {
  for_each          = toset(local.existing ? var.existing_database_cidrs : [])
  security_group_id = aws_security_group.controlplane.id
  cidr_ipv4         = each.value
  ip_protocol       = "tcp"
  from_port         = local.database.port
  to_port           = local.database.port
  description       = "the database"
}

# An Aurora cluster of this module's. Its storage, its snapshots, its Performance Insights and its
# master user's secret are under a key of its own, which RDS and Secrets Manager use for the
# account and nothing else does.
resource "aws_kms_key" "database" {
  count                   = local.aurora ? 1 : 0
  description             = "${local.name}: encrypts the Aurora cluster's storage and snapshots and its master user's secret"
  deletion_window_in_days = 30
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.database_key[0].json
  tags                    = merge(local.tags, { "spin:role" = "database" })
}

resource "aws_kms_alias" "database" {
  count         = local.aurora ? 1 : 0
  name          = "alias/spin-${local.name}-database"
  target_key_id = aws_kms_key.database[0].key_id
}

data "aws_iam_policy_document" "database_key" {
  count = local.aurora ? 1 : 0
  # As the disks' key (disks.tf): the account keeps the key, and does not use it.
  statement {
    sid    = "TheAccountKeepsTheKey"
    effect = "Allow"
    principals {
      type        = "AWS"
      identifiers = ["${local.arn}:iam::${local.account}:root"]
    }
    actions = [
      "kms:Describe*", "kms:List*", "kms:GetKeyPolicy", "kms:GetKeyRotationStatus",
      "kms:PutKeyPolicy", "kms:TagResource", "kms:UntagResource", "kms:CreateAlias", "kms:UpdateAlias",
      "kms:DeleteAlias", "kms:EnableKey", "kms:DisableKey", "kms:ScheduleKeyDeletion",
      "kms:CancelKeyDeletion", "kms:UpdateKeyDescription", "kms:EnableKeyRotation",
    ]
    resources = ["*"]
  }
  # Used only through RDS - the cluster's storage, snapshots and Performance Insights - and Secrets
  # Manager - its master user's secret - by a principal of the account, as the account's own
  # aws/rds and aws/secretsmanager keys are. Who reads the secret is the secret's reader's policy
  # (iam.tf) and the boundary, which keeps it the control plane's.
  statement {
    sid    = "ThroughRDSAndSecretsManager"
    effect = "Allow"
    principals {
      type        = "AWS"
      identifiers = ["*"]
    }
    actions   = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncrypt*", "kms:GenerateDataKey*", "kms:CreateGrant", "kms:ListGrants", "kms:DescribeKey"]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "kms:CallerAccount"
      values   = [local.account]
    }
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["rds.${local.region}.amazonaws.com", "secretsmanager.${local.region}.amazonaws.com"]
    }
  }
}

# Two zones: the writer's and the reader's, which Aurora fails over to.
resource "aws_db_subnet_group" "database" {
  count       = local.aurora ? 1 : 0
  name        = "${local.name}-database"
  description = "The ${local.name} installation's Aurora cluster"
  subnet_ids  = aws_subnet.public[*].id
  tags        = local.tags
}

# The control plane alone reaches the cluster, and the cluster reaches nothing: no public address
# (publicly_accessible below), though its subnets are the public ones.
resource "aws_security_group" "database" {
  count       = local.aurora ? 1 : 0
  name        = "${local.name}-database"
  description = "spin database: 5432 from the control plane only, nothing out"
  vpc_id      = aws_vpc.this.id
  tags        = merge(local.tags, { Name = "${local.name}-database" })
}

resource "aws_vpc_security_group_ingress_rule" "database_from_controlplane" {
  count                        = local.aurora ? 1 : 0
  security_group_id            = aws_security_group.database[0].id
  referenced_security_group_id = aws_security_group.controlplane.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  description                  = "the control plane"
}

resource "aws_vpc_security_group_egress_rule" "controlplane_to_database" {
  count                        = local.aurora ? 1 : 0
  security_group_id            = aws_security_group.controlplane.id
  referenced_security_group_id = aws_security_group.database[0].id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  description                  = "the database"
}

# TLS or nothing: a connection that does not ask for it is refused.
resource "aws_rds_cluster_parameter_group" "database" {
  count       = local.aurora ? 1 : 0
  name        = "${local.name}-database"
  family      = "aurora-postgresql${local.aurora_major}"
  description = "The ${local.name} installation's Aurora cluster: TLS only"
  parameter {
    name  = "rds.force_ssl"
    value = "1"
  }
  tags = local.tags
}

# The master user's password is RDS's: made, kept in Secrets Manager under the cluster's key and
# rotated by RDS, never in the state. A destroy keeps a final snapshot unless the installation is
# being removed, and deletion protection refuses one until then.
resource "aws_rds_cluster" "database" {
  count                           = local.aurora ? 1 : 0
  cluster_identifier              = "${local.name}-database"
  engine                          = "aurora-postgresql"
  engine_mode                     = "provisioned"
  engine_version                  = local.aurora_major
  database_name                   = var.database_name
  master_username                 = var.database_user
  manage_master_user_password     = true
  master_user_secret_kms_key_id   = aws_kms_key.database[0].arn
  port                            = 5432
  storage_encrypted               = true
  kms_key_id                      = aws_kms_key.database[0].arn
  db_subnet_group_name            = aws_db_subnet_group.database[0].name
  vpc_security_group_ids          = [aws_security_group.database[0].id]
  db_cluster_parameter_group_name = aws_rds_cluster_parameter_group.database[0].name
  backup_retention_period         = 7
  copy_tags_to_snapshot           = true
  deletion_protection             = !var.decommission
  skip_final_snapshot             = var.decommission
  final_snapshot_identifier       = "${local.name}-database-final"
  serverlessv2_scaling_configuration {
    min_capacity = var.database_min_acu
    max_capacity = var.database_max_acu
  }
  tags = merge(local.tags, { "spin:role" = "database" })
}

# The writer and a reader in another zone. Their certificates are under RDS's ECC384 CA, as the
# installation's own CA is P-384 (secrets.tf).
resource "aws_rds_cluster_instance" "database" {
  count                           = local.aurora ? 2 : 0
  identifier                      = "${local.name}-database-${count.index}"
  cluster_identifier              = aws_rds_cluster.database[0].id
  engine                          = aws_rds_cluster.database[0].engine
  engine_version                  = aws_rds_cluster.database[0].engine_version
  instance_class                  = "db.serverless"
  availability_zone               = local.zones[count.index]
  ca_cert_identifier              = "rds-ca-ecc384-g1"
  publicly_accessible             = false
  auto_minor_version_upgrade      = true
  performance_insights_enabled    = true
  performance_insights_kms_key_id = aws_kms_key.database[0].arn
  tags                            = merge(local.tags, { "spin:role" = "database" })
}
