// Security monitoring for cloudshiftlabs.net and watchpostit.com.
// The sites' APIs send their logs to Application Insights, which stores them in this Log Analytics
// workspace. Every request the traffic monitor sees is one "TRAFFIC {...}" line there, ready for KQL
// (queries: infra/kql/). A scheduled query emails you when someone is actively attacking.
//
// Cost: the first 5 GB of logs a month are free per billing account and the daily cap below keeps
// this under that. The alert rule is the only paid part, and it is only created when an email is set.

@description('Log Analytics workspace name.')
param workspaceName string

@description('Application Insights name.')
param appInsightsName string

@description('Region for both.')
param location string

@description('Most log data accepted per day, in GB, as text. 0.1 x 31 days = 3.1 GB, inside the free 5 GB.')
param dailyCapGb string = '0.1'

@description('Who gets the attack emails; separate several with commas. Empty = no alert is created. Comes from a GitHub secret, never committed.')
@secure()
param alertEmail string = ''

@description('Email when one site sees at least this many code-injection style requests in 15 minutes.')
param attackThreshold int = 5

@description('Email when one site sees at least this many suspicious requests of any kind in 15 minutes.')
param flaggedThreshold int = 50

@description('Tags applied to every resource.')
param tags object

var alertEmails = filter(map(split(alertEmail, ','), e => trim(e)), e => !empty(e))

resource workspace 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: workspaceName
  location: location
  tags: tags
  properties: {
    sku: {
      name: 'PerGB2018'
    }
    retentionInDays: 30
    workspaceCapping: {
      dailyQuotaGb: json(dailyCapGb)
    }
  }
}

resource appInsights 'Microsoft.Insights/components@2020-02-02' = {
  name: appInsightsName
  location: location
  tags: tags
  kind: 'web'
  properties: {
    Application_Type: 'web'
    WorkspaceResourceId: workspace.id
    DisableIpMasking: false
  }
}

resource emailMe 'Microsoft.Insights/actionGroups@2023-01-01' = if (!empty(alertEmails)) {
  name: 'site-attack-email'
  location: 'global'
  tags: tags
  properties: {
    groupShortName: 'SiteAttack'
    enabled: true
    emailReceivers: [
      for (email, i) in alertEmails: {
        name: 'owner-${i + 1}'
        emailAddress: email
        useCommonAlertSchema: true
      }
    ]
  }
}

resource attackAlert 'Microsoft.Insights/scheduledQueryRules@2023-12-01' = if (!empty(alertEmails)) {
  name: 'site-under-attack'
  location: location
  tags: tags
  properties: {
    displayName: 'A website is being attacked'
    description: 'Someone is sending attack requests to one of the sites. Open /admin-portal/traffic/ to see what they tried.'
    severity: 2
    enabled: true
    evaluationFrequency: 'PT15M'
    windowSize: 'PT15M'
    // After an email, stay quiet for 6 hours so one noisy bot doesn't fill the inbox.
    muteActionsDuration: 'PT6H'
    autoMitigate: false
    scopes: [
      workspace.id
    ]
    // The query runs before the first log arrives, when the table may not exist yet.
    skipQueryValidation: true
    criteria: {
      allOf: [
        {
          query: replace(
            replace(loadTextContent('../kql/alert-under-attack.kql'), '__ATTACKS__', string(attackThreshold)),
            '__FLAGGED__',
            string(flaggedThreshold)
          )
          timeAggregation: 'Count'
          operator: 'GreaterThan'
          threshold: 0
          failingPeriods: {
            numberOfEvaluationPeriods: 1
            minFailingPeriodsToAlert: 1
          }
        }
      ]
    }
    actions: {
      actionGroups: [
        emailMe.id
      ]
    }
  }
}

output workspaceName string = workspace.name
output appInsightsName string = appInsights.name
