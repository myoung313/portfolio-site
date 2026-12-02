// A free-tier (F0) Azure AI services account. Used twice: Content Safety and Language,
// which screen comments before they are published.
// Keys are never read or output here; they live only in the Static Web App settings.

@description('Name of the existing account.')
param name string

@description('Region of the existing account.')
param location string

@description('ContentSafety or TextAnalytics (Language).')
@allowed([
  'ContentSafety'
  'TextAnalytics'
])
param kind string

@description('Custom subdomain (the <name> in https://<name>.cognitiveservices.azure.com). Portal-created accounts use the account name. It cannot be changed once set.')
param customSubDomainName string = name

@description('Tags applied to the resource.')
param tags object

resource account 'Microsoft.CognitiveServices/accounts@2024-10-01' = {
  name: name
  location: location
  tags: tags
  kind: kind
  sku: {
    name: 'F0' // free tier, $0
  }
  identity: {
    type: 'SystemAssigned' // matches the live accounts (the portal turns this on by default)
  }
  properties: {
    customSubDomainName: customSubDomainName
    publicNetworkAccess: 'Enabled'
    networkAcls: {
      defaultAction: 'Allow'
    }
  }
}

output endpoint string = account.properties.endpoint
