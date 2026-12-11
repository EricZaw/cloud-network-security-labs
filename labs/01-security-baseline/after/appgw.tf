# --- Application Gateway: WAF in Prevention mode, HTTPS only, modern TLS ---

resource "azurerm_public_ip" "appgw" {
  name                = "pip-${local.name}-appgw"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = ["1", "2", "3"]
  tags                = local.tags
}

# FIX (CKV_AZURE_120): Web Application Firewall, OWASP managed rules, blocking (Prevention) mode.
resource "azurerm_web_application_firewall_policy" "this" {
  name                = "waf-${local.name}"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = local.tags

  policy_settings {
    enabled                     = true
    mode                        = "Prevention"
    request_body_check          = true
    file_upload_limit_in_mb     = 100
    max_request_body_size_in_kb = 128
  }

  managed_rules {
    managed_rule_set {
      type    = "OWASP"
      version = "3.2"
    }
  }
}

locals {
  appgw = {
    frontend_ip   = "fe-public"
    frontend_port = "fe-443"
    backend_pool  = "be-workload"
    backend_https = "be-https"
    listener      = "listener-https"
    rule          = "rule-https"
    ssl_cert      = "cert-kv"
  }
}

# FIX (CKV_AZURE_217, CKV_AZURE_218): HTTPS listener only, TLS 1.2+ policy, HTTPS to the backend too.
resource "azurerm_application_gateway" "this" {
  name                = "agw-${local.name}"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  firewall_policy_id  = azurerm_web_application_firewall_policy.this.id
  zones               = ["1", "2", "3"]
  tags                = local.tags

  sku {
    name = "WAF_v2"
    tier = "WAF_v2"
  }

  autoscale_configuration {
    min_capacity = 1
    max_capacity = 2
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.appgw.id]
  }

  ssl_policy {
    policy_type = "Predefined"
    policy_name = "AppGwSslPolicy20220101S"
  }

  ssl_certificate {
    name                = local.appgw.ssl_cert
    key_vault_secret_id = azurerm_key_vault_certificate.appgw.versionless_secret_id
  }

  gateway_ip_configuration {
    name      = "gw-ipcfg"
    subnet_id = azurerm_subnet.appgw.id
  }

  frontend_ip_configuration {
    name                 = local.appgw.frontend_ip
    public_ip_address_id = azurerm_public_ip.appgw.id
  }

  frontend_port {
    name = local.appgw.frontend_port
    port = 443
  }

  backend_address_pool {
    name = local.appgw.backend_pool
  }

  backend_http_settings {
    name                                = local.appgw.backend_https
    cookie_based_affinity               = "Disabled"
    port                                = 443
    protocol                            = "Https"
    request_timeout                     = 30
    pick_host_name_from_backend_address = true
  }

  http_listener {
    name                           = local.appgw.listener
    frontend_ip_configuration_name = local.appgw.frontend_ip
    frontend_port_name             = local.appgw.frontend_port
    protocol                       = "Https"
    ssl_certificate_name           = local.appgw.ssl_cert
  }

  request_routing_rule {
    name                       = local.appgw.rule
    priority                   = 100
    rule_type                  = "Basic"
    http_listener_name         = local.appgw.listener
    backend_address_pool_name  = local.appgw.backend_pool
    backend_http_settings_name = local.appgw.backend_https
  }

  depends_on = [azurerm_key_vault_access_policy.appgw]
}

resource "azurerm_monitor_diagnostic_setting" "appgw" {
  name                       = "diag-appgw"
  target_resource_id         = azurerm_application_gateway.this.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id

  enabled_log {
    category_group = "allLogs"
  }
}
