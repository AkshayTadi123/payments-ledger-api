# Ephemeral and write-only (_wo) values are never saved in the Terraform state file.
ephemeral "aws_secretsmanager_random_password" "database" {
  password_length     = 32
  exclude_punctuation = true
}

ephemeral "aws_secretsmanager_random_password" "api_key" {
  password_length     = 48
  exclude_punctuation = true
}

resource "aws_ssm_parameter" "database_password" {
  name             = "/${local.name}/database-password"
  type             = "SecureString"
  value_wo         = ephemeral.aws_secretsmanager_random_password.database.random_password
  value_wo_version = local.secrets_version
}

resource "aws_ssm_parameter" "api_key" {
  name             = "/${local.name}/api-key"
  type             = "SecureString"
  value_wo         = ephemeral.aws_secretsmanager_random_password.api_key.random_password
  value_wo_version = local.secrets_version
}
