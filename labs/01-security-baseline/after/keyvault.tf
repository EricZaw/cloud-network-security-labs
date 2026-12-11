# --- Key Vault: private, recoverable, keys and secrets that expire and rotate ---

# FIX (CKV_AZURE_42, CKV_AZURE_110, CKV_AZURE_109, CKV_AZURE_189):
# soft delete + purge protection, firewall default Deny, no public network access.
resource "azurerm_key_vault" "this" {
  name                          = "kv-${local.name}-${random_string.suffix.result}"
  location                      = azurerm_resource_group.this.location
  resource_group_name           = azurerm_resource_group.this.name
  tenant_id                     = data.azurerm_client_config.current.tenant_id
  sku_name                      = "premium" # HSM-backed keys
  soft_delete_retention_days    = 90
  purge_protection_enabled      = true
  public_network_access_enabled = false
  tags                          = local.tags

  network_acls {
    default_action = "Deny"
    bypass         = "AzureServices"
  }
}

# Least privilege: the deployer manages keys/secrets/certificates; workloads only get what they use.
resource "azurerm_key_vault_access_policy" "deployer" {
  key_vault_id = azurerm_key_vault.this.id
  tenant_id    = data.azurerm_client_config.current.tenant_id
  object_id    = data.azurerm_client_config.current.object_id

  key_permissions         = ["Create", "Get", "List", "Delete", "Recover", "GetRotationPolicy", "SetRotationPolicy"]
  secret_permissions      = ["Set", "Get", "List", "Delete", "Recover"]
  certificate_permissions = ["Create", "Get", "List", "Delete", "Recover"]
}

resource "azurerm_user_assigned_identity" "storage" {
  name                = "id-${local.name}-storage"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = local.tags
}

resource "azurerm_user_assigned_identity" "appgw" {
  name                = "id-${local.name}-appgw"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = local.tags
}

resource "azurerm_key_vault_access_policy" "storage" {
  key_vault_id    = azurerm_key_vault.this.id
  tenant_id       = data.azurerm_client_config.current.tenant_id
  object_id       = azurerm_user_assigned_identity.storage.principal_id
  key_permissions = ["Get", "WrapKey", "UnwrapKey"]
}

resource "azurerm_key_vault_access_policy" "appgw" {
  key_vault_id       = azurerm_key_vault.this.id
  tenant_id          = data.azurerm_client_config.current.tenant_id
  object_id          = azurerm_user_assigned_identity.appgw.principal_id
  secret_permissions = ["Get"]
}

resource "azurerm_key_vault_access_policy" "disk" {
  key_vault_id    = azurerm_key_vault.this.id
  tenant_id       = azurerm_disk_encryption_set.this.identity[0].tenant_id
  object_id       = azurerm_disk_encryption_set.this.identity[0].principal_id
  key_permissions = ["Get", "WrapKey", "UnwrapKey"]
}

# FIX (CKV_AZURE_112, CKV_AZURE_40): HSM-backed key with an expiry date and automatic rotation.
resource "azurerm_key_vault_key" "cmk" {
  name            = "cmk-${local.name}"
  key_vault_id    = azurerm_key_vault.this.id
  key_type        = "RSA-HSM"
  key_size        = 3072
  key_opts        = ["wrapKey", "unwrapKey"]
  expiration_date = var.key_expiry
  tags            = local.tags

  rotation_policy {
    expire_after         = "P365D"
    notify_before_expiry = "P30D"

    automatic {
      time_before_expiry = "P60D"
    }
  }

  depends_on = [azurerm_key_vault_access_policy.deployer]
}

resource "random_password" "app" {
  length  = 32
  special = true
}

# FIX (CKV_AZURE_41, CKV_AZURE_114): secrets have a content type and an expiry date.
resource "azurerm_key_vault_secret" "app" {
  name            = "app-db-password"
  key_vault_id    = azurerm_key_vault.this.id
  value           = random_password.app.result
  content_type    = "password"
  expiration_date = var.key_expiry
  tags            = local.tags

  depends_on = [azurerm_key_vault_access_policy.deployer]
}

# TLS certificate for the Application Gateway listener (self-signed for the lab; a real bank uses its PKI).
resource "azurerm_key_vault_certificate" "appgw" {
  name         = "appgw-${local.name}"
  key_vault_id = azurerm_key_vault.this.id
  tags         = local.tags

  certificate_policy {
    issuer_parameters {
      name = "Self"
    }

    key_properties {
      exportable = true
      key_size   = 2048
      key_type   = "RSA"
      reuse_key  = false
    }

    secret_properties {
      content_type = "application/x-pkcs12"
    }

    x509_certificate_properties {
      subject            = "CN=lab01.example.internal"
      validity_in_months = 12
      key_usage          = ["digitalSignature", "keyEncipherment"]
      extended_key_usage = ["1.3.6.1.5.5.7.3.1"]
    }

    lifetime_action {
      action {
        action_type = "AutoRenew"
      }

      trigger {
        days_before_expiry = 30
      }
    }
  }

  depends_on = [azurerm_key_vault_access_policy.deployer]
}

# FIX (CKV2_AZURE_32): Key Vault reachable only through a private endpoint.
resource "azurerm_private_endpoint" "key_vault" {
  name                = "pe-${local.name}-kv"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  subnet_id           = azurerm_subnet.private_endpoints.id
  tags                = local.tags

  private_service_connection {
    name                           = "psc-kv"
    private_connection_resource_id = azurerm_key_vault.this.id
    subresource_names              = ["vault"]
    is_manual_connection           = false
  }
}

resource "azurerm_monitor_diagnostic_setting" "key_vault" {
  name                       = "diag-kv"
  target_resource_id         = azurerm_key_vault.this.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id

  enabled_log {
    category_group = "audit"
  }
}
