# Event Hubs Standard (the Kafka endpoint is not offered on Basic). Local equivalent: Kafka.
resource "azurerm_eventhub_namespace" "main" {
  name                = "ehns-lakehouse-${random_string.suffix.result}"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  sku                 = "Standard"
  capacity            = 2
  tags                = local.tags
}

resource "azurerm_eventhub" "orders" {
  name              = "orders"
  namespace_id      = azurerm_eventhub_namespace.main.id
  partition_count   = 3
  message_retention = 1
}

resource "azurerm_eventhub_namespace_authorization_rule" "apps" {
  name                = "lakehouse-apps"
  namespace_name      = azurerm_eventhub_namespace.main.name
  resource_group_name = azurerm_resource_group.main.name
  listen              = true
  send                = true
  manage              = false
}
