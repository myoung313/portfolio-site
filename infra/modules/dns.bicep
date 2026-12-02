// Public Azure DNS zone for cloudshiftlabs.net (GoDaddy is only the registrar).
//
// Only the zone itself is declared. Its records (MX, SPF, DKIM, DMARC, the Static Web App
// validation records) are left exactly as they are: deployments run in Incremental mode, so
// records that are not in this file are never touched. Moving records into code is a planned
// next step, done one record at a time with what-if, because one wrong TXT value breaks email.

@description('The DNS zone name.')
param zoneName string

@description('Tags applied to the zone.')
param tags object

resource zone 'Microsoft.Network/dnsZones@2018-05-01' = {
  name: zoneName
  location: 'global'
  tags: tags
  properties: {
    zoneType: 'Public'
  }
}

output nameServers array = zone.properties.nameServers
