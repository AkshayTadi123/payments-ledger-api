resource "aws_security_group" "database" {
  name        = "${local.name}-database"
  description = "Ledger database"
  vpc_id      = data.aws_vpc.default.id
}

resource "aws_vpc_security_group_ingress_rule" "database_from_app" {
  security_group_id            = aws_security_group.database.id
  referenced_security_group_id = aws_security_group.app.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

resource "aws_db_instance" "ledger" {
  identifier     = local.name
  engine         = "postgres"
  engine_version = "18"
  instance_class = "db.t4g.micro"

  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true

  db_name             = "ledger"
  username            = "ledger"
  password_wo         = ephemeral.aws_secretsmanager_random_password.database.random_password
  password_wo_version = local.secrets_version

  multi_az               = false
  publicly_accessible    = false
  vpc_security_group_ids = [aws_security_group.database.id]

  # This is a demo: terraform destroy deletes the data without a backup.
  skip_final_snapshot = true
}
