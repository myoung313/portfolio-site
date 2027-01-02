// The site's API in its own Function App (Flex Consumption: billed per use, no idle cost).
// Deployed once, on 2027-01-02. Don't redeploy it over the live app: that would wipe its settings. It is a separate template so
// that main.bicep's "no new core resources" guard stays strict.
// Don't redeploy this over the live app: its app settings (secrets) are copied in by the workflow
// and a redeploy would wipe them. The workflow skips this template when the app already exists.

param location string = 'eastus'
param storageAccountName string = 'cloudshiftcontact'
param appName string = 'cloudshift-api-${uniqueString(resourceGroup().id)}'
param tags object = {
  project: 'cloudshiftlabs'
  env: 'prod'
  managedBy: 'bicep'
  repo: 'myoung313/portfolio-site'
}

var releases = 'api-releases'

resource storage 'Microsoft.Storage/storageAccounts@2023-05-01' existing = {
  name: storageAccountName

  resource blobs 'blobServices' existing = {
    name: 'default'
  }
}

resource releaseContainer 'Microsoft.Storage/storageAccounts/blobServices/containers@2023-05-01' = {
  parent: storage::blobs
  name: releases
  properties: {
    publicAccess: 'None'
  }
}

resource plan 'Microsoft.Web/serverfarms@2024-04-01' = {
  name: '${appName}-plan'
  location: location
  tags: tags
  kind: 'functionapp'
  sku: {
    name: 'FC1'
    tier: 'FlexConsumption'
  }
  properties: {
    reserved: true
  }
}

resource api 'Microsoft.Web/sites@2024-04-01' = {
  name: appName
  location: location
  tags: tags
  kind: 'functionapp,linux'
  properties: {
    serverFarmId: plan.id
    httpsOnly: true
    siteConfig: {
      minTlsVersion: '1.2'
      appSettings: [
        {
          name: 'AzureWebJobsStorage'
          value: 'DefaultEndpointsProtocol=https;AccountName=${storage.name};AccountKey=${storage.listKeys().keys[0].value};EndpointSuffix=${environment().suffixes.storage}'
        }
      ]
    }
    functionAppConfig: {
      deployment: {
        storage: {
          type: 'blobContainer'
          value: '${storage.properties.primaryEndpoints.blob}${releases}'
          authentication: {
            type: 'StorageAccountConnectionString'
            storageAccountConnectionStringName: 'AzureWebJobsStorage'
          }
        }
      }
      runtime: {
        name: 'node'
        version: '22'
      }
      scaleAndConcurrency: {
        instanceMemoryMB: 512
        maximumInstanceCount: 40
      }
    }
  }
  dependsOn: [
    releaseContainer
  ]
}

output appName string = api.name
