# Basic C0 takes about 25 minutes to create, so Terraform starts it with the first resources.
# TLS 1.2 only, no plain port; access is by key (no VNet injection below the Premium tier).
resource "azurerm_redis_cache" "main" {
  name                 = "redis-slo-${random_string.suffix.result}"
  location             = azurerm_resource_group.main.location
  resource_group_name  = azurerm_resource_group.main.name
  capacity             = 0
  family               = "C"
  sku_name             = "Basic"
  non_ssl_port_enabled = false
  minimum_tls_version  = "1.2"
  tags                 = local.tags

  redis_configuration {}
}
