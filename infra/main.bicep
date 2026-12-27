// CloudShift Labs (cloudshiftlabs.net): the whole site's Azure footprint as code.
//
// Deployed to the existing resource group "rg-porfolio" by .github/workflows/infra.yml.
// It DESCRIBES resources that already exist. Every change is previewed with what-if first,
// and the workflow refuses to continue if what-if wants to create a core resource (a sign the
// names or regions in main.bicepparam don't match what is live) or delete anything.
//
// Secrets never live here. Connection strings and API keys stay in the Static Web App settings.

targetScope = 'resourceGroup'

// ---------- Parameters (values are in main.bicepparam) ----------

@description('Tags put on every resource.')
param tags object

@description('Static Web App name.')
param staticWebAppName string

@description('Storage account name.')
param storageAccountName string

@description('Storage account region (must match the live resource).')
param storageLocation string

@description('Storage redundancy SKU (must match the live resource).')
param storageSkuName string

@description('Tables used by the API.')
param tableNames array

@description('Content Safety account name. Leave empty to leave it out of the deployment.')
param contentSafetyName string = ''

@description('Language account name. Leave empty to leave it out of the deployment.')
param languageName string = ''

@description('Region of the two AI accounts.')
param aiLocation string

@description('Public DNS zone name.')
param dnsZoneName string

@description('Regions allowed by the location guardrail.')
param allowedLocations array

@description('Tag name the tagging guardrail reports on.')
param requiredTagName string

@description('Resource types blocked by the cost guardrail.')
param blockedResourceTypes array

@description('Log Analytics workspace that receives both sites\' security logs.')
param logWorkspaceName string

@description('Application Insights resource both sites report to.')
param appInsightsName string

@description('Region for the monitoring resources.')
param monitoringLocation string

@description('Email for attack alerts. Empty = no alert. Set from the ALERT_EMAIL GitHub secret.')
@secure()
param alertEmail string = ''

// ---------- Resources ----------

module web 'modules/staticWebApp.bicep' = {
  name: 'web'
  params: {
    name: staticWebAppName
    tags: tags
  }
}

module storage 'modules/storage.bicep' = {
  name: 'storage'
  params: {
    name: storageAccountName
    location: storageLocation
    skuName: storageSkuName
    tableNames: tableNames
    tags: tags
  }
}

module contentSafety 'modules/cognitive.bicep' = if (!empty(contentSafetyName)) {
  name: 'contentSafety'
  params: {
    name: contentSafetyName
    location: aiLocation
    kind: 'ContentSafety'
    tags: tags
  }
}

module language 'modules/cognitive.bicep' = if (!empty(languageName)) {
  name: 'language'
  params: {
    name: languageName
    location: aiLocation
    kind: 'TextAnalytics'
    tags: tags
  }
}

module dns 'modules/dns.bicep' = {
  name: 'dns'
  params: {
    zoneName: dnsZoneName
    tags: tags
  }
}

module monitoring 'modules/monitoring.bicep' = {
  name: 'monitoring'
  params: {
    workspaceName: logWorkspaceName
    appInsightsName: appInsightsName
    location: monitoringLocation
    alertEmail: alertEmail
    tags: tags
  }
}

module guardrails 'modules/policies.bicep' = {
  name: 'guardrails'
  params: {
    allowedLocations: allowedLocations
    requiredTagName: requiredTagName
    blockedResourceTypes: blockedResourceTypes
  }
}

// ---------- Outputs (nothing secret) ----------

output siteHostname string = web.outputs.defaultHostname
output siteSku string = web.outputs.skuName
output siteLocation string = web.outputs.location
output tableEndpoint string = storage.outputs.tableEndpoint
output dnsNameServers array = dns.outputs.nameServers
output policyAssignments array = guardrails.outputs.assignmentNames
output monitoringAlertOn bool = monitoring.outputs.alertOn
