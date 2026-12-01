// Azure Policy guardrails for the resource group. All of them are Microsoft built-in definitions,
// assigned at resource-group scope. Azure Policy on Azure resources is free, so this costs $0.
//
// None of these need a managed identity (no Modify/DeployIfNotExists effects), which keeps the
// GitHub deployment identity's permissions small.

@description('Regions resources in this group may be created in. "global" resources (DNS) are always allowed by the built-in definition.')
param allowedLocations array

@description('Tag every resource should carry. Reported on, not enforced, so a portal click never gets blocked.')
param requiredTagName string

@description('Expensive resource types that are blocked outright, as a "surprise bill" guard.')
param blockedResourceTypes array

// Built-in policy definition IDs (same in every tenant)
var builtIn = {
  allowedLocations: 'e56962a6-4747-49cd-b67b-bf8b01975c4c'
  notAllowedResourceTypes: '6c112d4e-5bc7-47ae-a041-ea2d9dccd749'
  requireTag: '871b6d14-10aa-478d-b590-94f262ecfa99'
  storageSecureTransfer: '404c3081-a854-4457-ae30-26a93ef643f9'
  storageMinTls: 'fe83a0eb-a853-422d-aac2-1bffd182c5d0'
  storageNoPublicBlob: '4fa4b6c0-31ca-4c0d-b10d-24b96f62a751'
}

var assignments = [
  {
    name: 'guard-allowed-locations'
    displayName: 'Guardrail: only approved Azure regions'
    definition: builtIn.allowedLocations
    enforce: true
    parameters: {
      listOfAllowedLocations: { value: allowedLocations }
    }
    message: 'This resource group only allows these regions: ${join(allowedLocations, ', ')}.'
  }
  {
    name: 'guard-blocked-types'
    displayName: 'Guardrail: block expensive resource types'
    definition: builtIn.notAllowedResourceTypes
    enforce: true
    parameters: {
      listOfResourceTypesNotAllowed: { value: blockedResourceTypes }
    }
    message: 'This resource type is blocked here to keep the monthly bill near $0.'
  }
  {
    name: 'guard-require-tag'
    displayName: 'Guardrail: resources should have a "${requiredTagName}" tag (report only)'
    definition: builtIn.requireTag
    enforce: false // DoNotEnforce = shows up in Compliance, never blocks
    parameters: {
      tagName: { value: requiredTagName }
    }
    message: 'Add a "${requiredTagName}" tag so costs can be traced.'
  }
  {
    name: 'guard-storage-https'
    displayName: 'Guardrail: storage must require HTTPS'
    definition: builtIn.storageSecureTransfer
    enforce: true
    parameters: {
      effect: { value: 'Deny' }
    }
    message: 'Storage accounts must have "Secure transfer required" turned on.'
  }
  {
    name: 'guard-storage-tls12'
    displayName: 'Guardrail: storage must use TLS 1.2 or newer'
    definition: builtIn.storageMinTls
    enforce: true
    parameters: {
      effect: { value: 'Deny' }
      minimumTlsVersion: { value: 'TLS1_2' }
    }
    message: 'Storage accounts must set Minimum TLS version to 1.2.'
  }
  {
    name: 'guard-storage-no-public-blob'
    displayName: 'Guardrail: no anonymous public blob access'
    definition: builtIn.storageNoPublicBlob
    enforce: true
    parameters: {
      effect: { value: 'Deny' }
    }
    message: 'Storage accounts must not allow anonymous blob access.'
  }
]

resource policyAssignments 'Microsoft.Authorization/policyAssignments@2024-04-01' = [
  for a in assignments: {
    name: a.name
    properties: {
      displayName: a.displayName
      description: 'Managed by Bicep in github.com/myoung313/portfolio-site (infra/). Change it there, not in the portal.'
      policyDefinitionId: tenantResourceId('Microsoft.Authorization/policyDefinitions', a.definition)
      enforcementMode: a.enforce ? 'Default' : 'DoNotEnforce'
      parameters: a.parameters
      nonComplianceMessages: [
        {
          message: a.message
        }
      ]
    }
  }
]

output assignmentNames array = [for (a, i) in assignments: policyAssignments[i].name]
