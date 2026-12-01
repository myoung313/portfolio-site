// Azure Static Web App that serves cloudshiftlabs.net (site/ + the managed Functions in api/).
//
// What is deliberately NOT here:
// - App settings (ANTHROPIC_API_KEY, CONTACT_STORAGE_CONNECTION_STRING, ...). They are secrets, so they
//   stay in the portal (Static Web App > Settings > Environment variables) and never go in Git.
// - Custom domains (apex + www). They are already validated with TXT/CNAME records; re-declaring them
//   can restart validation, so they stay as they are. See infra/README.md "What is not managed (yet)".

@description('Name of the existing Static Web App.')
param name string

@description('Region the Static Web App lives in. Must match the live resource (location cannot change).')
param location string

@description('Tags applied to the resource.')
param tags object

resource swa 'Microsoft.Web/staticSites@2024-04-01' = {
  name: name
  location: location
  tags: tags
  sku: {
    name: 'Free'
    tier: 'Free'
  }
  properties: {
    stagingEnvironmentPolicy: 'Enabled' // preview sites for pull requests
    allowConfigFileUpdates: true // staticwebapp.config.json is honoured on deploy
  }
}

output defaultHostname string = swa.properties.defaultHostname
