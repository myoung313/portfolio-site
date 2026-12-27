using 'main.bicep'

// Values for the live CloudShift Labs site. None of these are secrets.
// Names, regions and SKUs below were confirmed against the live inventory on 2026-12-02.

param tags = {
  project: 'cloudshiftlabs'
  env: 'prod'
  managedBy: 'bicep'
  repo: 'myoung313/portfolio-site'
}

// Static Web App (Free plan, Central US); only its tags are managed, see modules/staticWebApp.bicep
param staticWebAppName = 'portfolio-site'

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
  'TrafficEvents'
  'VisitRateLimit'
]

// Free (F0) AI accounts that screen comments (East US)
param contentSafetyName = 'cloudshift-safety'
param languageName = 'cloudshift-language'
param aiLocation = 'eastus'

// DNS
param dnsZoneName = 'cloudshiftlabs.net'

// Security monitoring for both sites (new resources, created by the first deploy)
param logWorkspaceName = 'cloudshift-logs'
param appInsightsName = 'cloudshift-insights'
param monitoringLocation = 'eastus'
param alertEmail = readEnvironmentVariable('ALERT_EMAIL', '')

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
