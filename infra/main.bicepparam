using 'main.bicep'

// Values for the live CloudShift Labs site. None of these are secrets.
// Regions and the storage SKU are best guesses until the first what-if run confirms them:
// the "Inventory" section of the workflow summary prints the live values to copy here.

param tags = {
  project: 'cloudshiftlabs'
  env: 'prod'
  managedBy: 'bicep'
  repo: 'myoung313/portfolio-site'
}

// Static Web App (Free plan)
param staticWebAppName = 'portfolio-site'
param staticWebAppLocation = 'eastus2'

// Storage (Table storage for the API)
param storageAccountName = 'cloudshiftcontact'
param storageLocation = 'eastus'
param storageSkuName = 'Standard_LRS'
param tableNames = [
  'AskFeedback'
  'AskUsage'
  'CheckupRateLimit'
  'CommentRateLimit'
  'ContactRateLimit'
  'ContactSubmissions'
  'DomainChecks'
  'LeaderboardRateLimit'
  'PhishScores'
  'PortalAccess'
  'RatingRateLimit'
  'ReadinessAssessments'
  'ReadinessRateLimit'
  'ReadinessRequests'
  'SiteComments'
  'SiteRatings'
  'SiteRatingSummary'
  'SiteVisits'
  'VisitRateLimit'
]

// Free (F0) AI accounts that screen comments. Fill in the names from the Inventory list;
// while empty they are simply left out of the deployment.
param contentSafetyName = ''
param languageName = ''
param aiLocation = 'eastus'

// DNS
param dnsZoneName = 'cloudshiftlabs.net'

// Guardrails
param allowedLocations = [
  'eastus'
  'eastus2'
  'centralus'
]
param requiredTagName = 'project'
param blockedResourceTypes = [
  'Microsoft.Network/azureFirewalls'
  'Microsoft.Network/applicationGateways'
  'Microsoft.Network/virtualNetworkGateways'
  'Microsoft.Network/bastionHosts'
  'Microsoft.Network/ddosProtectionPlans'
  'Microsoft.Network/frontDoors'
  'Microsoft.Sql/managedInstances'
  'Microsoft.AVS/privateClouds'
  'Microsoft.Databricks/workspaces'
  'Microsoft.Synapse/workspaces'
]
