// Storage account behind the site's API (contact form, ratings, leaderboard, visit counter, ...).
// Only Table storage is used. The API reaches it with the connection string in the Static Web App's
// CONTACT_STORAGE_CONNECTION_STRING setting, so shared key access has to stay on.

@description('Name of the existing storage account.')
param name string

@description('Region of the existing storage account (cannot change).')
param location string

@description('Redundancy SKU. Must match the live account, or the deploy will change redundancy (and cost).')
@allowed([
  'Standard_LRS'
  'Standard_ZRS'
  'Standard_GRS'
  'Standard_RAGRS'
])
param skuName string

@description('Tables the API uses. The API also creates them on first use, so listing them here is documentation plus drift protection.')
param tableNames array

@description('Tags applied to the resource.')
param tags object

resource account 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: name
  location: location
  tags: tags
  kind: 'StorageV2'
  sku: {
    name: skuName
  }
  properties: {
    accessTier: 'Hot'
    // Hardening that matches the Azure Policy guardrails in policies.bicep
    supportsHttpsTrafficOnly: true
    minimumTlsVersion: 'TLS1_2'
    allowBlobPublicAccess: false
    // Needed: the API signs requests with the account key from the connection string.
    allowSharedKeyAccess: true
    publicNetworkAccess: 'Enabled'
  }
}

resource tableService 'Microsoft.Storage/storageAccounts/tableServices@2023-05-01' = {
  parent: account
  name: 'default'
}

resource tables 'Microsoft.Storage/storageAccounts/tableServices/tables@2023-05-01' = [
  for t in tableNames: {
    parent: tableService
    name: t
  }
]

output tableEndpoint string = account.properties.primaryEndpoints.table
