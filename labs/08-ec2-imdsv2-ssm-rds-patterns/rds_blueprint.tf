# =============================================================================
# Production High-Availability RDS PostgreSQL Blueprint (Scanned by Trivy!)
# Demonstrates:
#   - Multi-AZ synchronous standby failover (RPO = 0)
#   - Zero plaintext passwords in Terraform (`manage_master_user_password = true`)
#   - Passwordless IAM Database Authentication (`iam_database_authentication_enabled = true`)
#   - KMS CMK encrypted storage + Performance Insights + 14-day automated backups
# =============================================================================
resource "aws_db_subnet_group" "isolated_postgres" {
  count      = var.use_localstack ? 0 : 1
  name       = "${local.name_prefix}-isolated-postgres-subnets"
  subnet_ids = aws_subnet.isolated_db[*].id
}

resource "aws_db_instance" "postgres_ha" {
  count = var.use_localstack ? 0 : 1

  identifier                          = "${local.name_prefix}-postgres-ha"
  engine                              = "postgres"
  engine_version                      = "16.4"
  instance_class                      = "db.t4g.micro"
  allocated_storage                   = 20
  storage_type                        = "gp3"
  storage_encrypted                   = true
  kms_key_id                          = aws_kms_key.compute_db.arn
  db_name                             = "platform"
  username                            = "postgres_admin"
  manage_master_user_password         = true
  master_user_secret_kms_key_id       = aws_kms_key.compute_db.arn
  iam_database_authentication_enabled = true

  multi_az                  = true
  publicly_accessible       = false
  db_subnet_group_name      = aws_db_subnet_group.isolated_postgres[0].name
  vpc_security_group_ids    = [aws_security_group.rds_postgres.id]
  backup_retention_period   = 14
  deletion_protection       = true
  skip_final_snapshot       = false
  final_snapshot_identifier = "${local.name_prefix}-postgres-final-snap"

  performance_insights_enabled    = true
  performance_insights_kms_key_id = aws_kms_key.compute_db.arn
  enabled_cloudwatch_logs_exports = ["postgresql", "upgrade"]
}
