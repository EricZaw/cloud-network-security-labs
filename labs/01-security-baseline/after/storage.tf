# --- Storage and disks: private, encrypted with our own key, recoverable ---

# FIX (CKV_AZURE_59, CKV_AZURE_190, CKV2_AZURE_47, CKV_AZURE_44, CKV2_AZURE_40, CKV2_AZURE_1,
#      CKV2_AZURE_38, CKV2_AZURE_41, CKV_AZURE_33, CKV_AZURE_36)
resource "azurerm_storage_account" "this" {
  name                              = "st${var.prefix}${var.environment}${random_string.suffix.result}"
  resource_group_name               = azurerm_resource_group.this.name
  location                          = azurerm_resource_group.this.location
  account_tier                      = "Standard"
  account_replication_type          = "GZRS" # zone-redundant + geo copy (resilience, see the DR labs)
  min_tls_version                   = "TLS1_2"
  https_traffic_only_enabled        = true
  public_network_access_enabled     = false
  allow_nested_items_to_be_public   = false
  shared_access_key_enabled         = false # Entra ID only, no shared keys
  infrastructure_encryption_enabled = true
  local_user_enabled                = false
  tags                              = local.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.storage.id]
  }

  customer_managed_key {
    key_vault_key_id          = azurerm_key_vault_key.cmk.versionless_id
    user_assigned_identity_id = azurerm_user_assigned_identity.storage.id
  }

  blob_properties {
    versioning_enabled = true

    delete_retention_policy {
      days = 30
    }

    container_delete_retention_policy {
      days = 30
    }
  }

  queue_properties {
    logging {
      delete                = true
      read                  = true
      write                 = true
      version               = "1.0"
      retention_policy_days = 90
    }
  }

  sas_policy {
    expiration_period = "01.00:00:00"
    expiration_action = "Log"
  }

  network_rules {
    default_action = "Deny"
    bypass         = ["AzureServices", "Logging", "Metrics"]
  }

  depends_on = [azurerm_key_vault_access_policy.storage]
}

# FIX (CKV2_AZURE_33): reachable only through a private endpoint.
resource "azurerm_private_endpoint" "storage_blob" {
  name                = "pe-${local.name}-blob"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  subnet_id           = azurerm_subnet.private_endpoints.id
  tags                = local.tags

  private_service_connection {
    name                           = "psc-blob"
    private_connection_resource_id = azurerm_storage_account.this.id
    subresource_names              = ["blob"]
    is_manual_connection           = false
  }
}

resource "azurerm_disk_encryption_set" "this" {
  name                = "des-${local.name}"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  key_vault_key_id    = azurerm_key_vault_key.cmk.versionless_id
  tags                = local.tags

  identity {
    type = "SystemAssigned"
  }
}

# FIX (CKV_AZURE_2, CKV_AZURE_93, CKV_AZURE_251): encrypted with our key, no public network access.
resource "azurerm_managed_disk" "data" {
  name                          = "disk-${local.name}-data"
  location                      = azurerm_resource_group.this.location
  resource_group_name           = azurerm_resource_group.this.name
  storage_account_type          = "StandardSSD_ZRS"
  create_option                 = "Empty"
  disk_size_gb                  = 8
  disk_encryption_set_id        = azurerm_disk_encryption_set.this.id
  public_network_access_enabled = false
  network_access_policy         = "DenyAll"
  tags                          = local.tags

  depends_on = [azurerm_key_vault_access_policy.disk]
}
