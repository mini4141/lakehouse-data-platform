# Key Vault holds the generated and issued secrets; scripts/deploy.sh reads them from here.
resource "azurerm_key_vault" "main" {
  name                       = "kv-lh-${random_string.suffix.result}"
  resource_group_name        = azurerm_resource_group.main.name
  location                   = azurerm_resource_group.main.location
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  purge_protection_enabled   = false
  soft_delete_retention_days = 7
  tags                       = local.tags
}

resource "azurerm_role_assignment" "deployer_secrets" {
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.current.object_id
}

# Role assignments take a while to propagate.
resource "time_sleep" "rbac" {
  depends_on      = [azurerm_role_assignment.deployer_secrets]
  create_duration = "90s"
}

resource "azurerm_key_vault_secret" "pg_password" {
  name         = "pg-password"
  value        = random_password.pg.result
  key_vault_id = azurerm_key_vault.main.id
  depends_on   = [time_sleep.rbac]
}

resource "azurerm_key_vault_secret" "storage_key" {
  name         = "storage-key"
  value        = azurerm_storage_account.lake.primary_access_key
  key_vault_id = azurerm_key_vault.main.id
  depends_on   = [time_sleep.rbac]
}

resource "azurerm_key_vault_secret" "eventhubs_connection" {
  name         = "eventhubs-connection"
  value        = azurerm_eventhub_namespace_authorization_rule.apps.primary_connection_string
  key_vault_id = azurerm_key_vault.main.id
  depends_on   = [time_sleep.rbac]
}
