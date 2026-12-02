// Azure Static Web App that serves cloudshiftlabs.net (site/ + the managed Functions in api/).
// Live facts (confirmed by the first what-if inventory): Free plan, Central US, linked to
// github.com/myoung313/portfolio-site (branch main), deploys with a deployment token.
//
// Why this module tags the site instead of re-declaring it:
// a full PUT of Microsoft.Web/staticSites without the GitHub repository token would drop the
// site's repository link (repositoryUrl, branch, provider, deploymentAuthPolicy), which the
// first what-if showed. So the site is referenced as `existing`, its Free SKU and region are
// checked by the outputs, and only its tags are managed (through the tags extension resource,
// which never touches the site's own settings).
//
// Also deliberately NOT here:
// - App settings (ANTHROPIC_API_KEY, CONTACT_STORAGE_CONNECTION_STRING, ...). They are secrets,
//   so they stay in the portal (Static Web App > Settings > Environment variables).
// - Custom domains (apex + www). Re-declaring them can restart validation.

@description('Name of the existing Static Web App.')
param name string

@description('Tags applied to the resource.')
param tags object

resource swa 'Microsoft.Web/staticSites@2024-04-01' existing = {
  name: name
}

resource swaTags 'Microsoft.Resources/tags@2024-03-01' = {
  name: 'default'
  scope: swa
  properties: {
    tags: tags
  }
}

output defaultHostname string = swa.properties.defaultHostname
output skuName string = swa.sku.name
output location string = swa.location
