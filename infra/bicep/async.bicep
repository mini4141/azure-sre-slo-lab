// Async path: Service Bus queue `checks` and a Python Function App (Flex Consumption) that handles each message and
// writes the verdict to a blob. The Azure counterpart of a CloudFormation stack with a queue and a Lambda.
param location string = resourceGroup().location
param tags object = {
  Project: 'azure-sre-slo-lab'
  Ephemeral: 'true'
  ManagedBy: 'bicep'
  Owner: 'alvieirvansyah'
}

var suffix = take(uniqueString(resourceGroup().id), 5)
var storageName = 'stslofn${suffix}'
var sbName = 'sb-slo-${suffix}'
var planName = 'plan-slo-fn'
var functionName = 'func-slo-${suffix}'

resource storage 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: storageName
  location: location
  tags: tags
  sku: { name: 'Standard_LRS' }
  kind: 'StorageV2'
  properties: {
    minimumTlsVersion: 'TLS1_2'
    allowBlobPublicAccess: false
    supportsHttpsTrafficOnly: true
  }
}

resource blobService 'Microsoft.Storage/storageAccounts/blobServices@2023-05-01' = {
  parent: storage
  name: 'default'
}

resource checksContainer 'Microsoft.Storage/storageAccounts/blobServices/containers@2023-05-01' = {
  parent: blobService
  name: 'checks'
}

resource sb 'Microsoft.ServiceBus/namespaces@2024-01-01' = {
  name: sbName
  location: location
  tags: tags
  sku: { name: 'Basic', tier: 'Basic' }
}

resource queue 'Microsoft.ServiceBus/namespaces/queues@2024-01-01' = {
  parent: sb
  name: 'checks'
  properties: { maxDeliveryCount: 5, lockDuration: 'PT1M' }
}

resource sendRule 'Microsoft.ServiceBus/namespaces/authorizationRules@2024-01-01' = {
  parent: sb
  name: 'send'
  properties: { rights: ['Send'] }
}

resource functionRule 'Microsoft.ServiceBus/namespaces/authorizationRules@2024-01-01' = {
  parent: sb
  name: 'functions'
  properties: { rights: ['Listen', 'Send', 'Manage'] }
}

// Flex Consumption: the classic Consumption plan (Y1) has quota 0 in this subscription.
resource plan 'Microsoft.Web/serverfarms@2023-12-01' = {
  name: planName
  location: location
  tags: tags
  kind: 'functionapp'
  sku: { name: 'FC1', tier: 'FlexConsumption' }
  properties: { reserved: true }
}

resource deployContainer 'Microsoft.Storage/storageAccounts/blobServices/containers@2023-05-01' = {
  parent: blobService
  name: 'deploy'
}

var storageConnection = 'DefaultEndpointsProtocol=https;AccountName=${storage.name};AccountKey=${storage.listKeys().keys[0].value};EndpointSuffix=${environment().suffixes.storage}'

resource functionApp 'Microsoft.Web/sites@2023-12-01' = {
  name: functionName
  location: location
  tags: tags
  kind: 'functionapp,linux'
  identity: { type: 'SystemAssigned' }
  properties: {
    serverFarmId: plan.id
    httpsOnly: true
    functionAppConfig: {
      deployment: {
        storage: {
          type: 'blobContainer'
          value: '${storage.properties.primaryEndpoints.blob}${deployContainer.name}'
          authentication: { type: 'StorageAccountConnectionString', storageAccountConnectionStringName: 'DEPLOYMENT_STORAGE_CONNECTION_STRING' }
        }
      }
      scaleAndConcurrency: { maximumInstanceCount: 40, instanceMemoryMB: 2048 }
      runtime: { name: 'python', version: '3.12' }
    }
    siteConfig: {
      minTlsVersion: '1.2'
      ftpsState: 'Disabled'
      appSettings: [
        { name: 'AzureWebJobsStorage', value: storageConnection }
        { name: 'DEPLOYMENT_STORAGE_CONNECTION_STRING', value: storageConnection }
        { name: 'ServiceBusConnection', value: functionRule.listKeys().primaryConnectionString }
      ]
    }
  }
}

output serviceBusName string = sb.name
output functionAppName string = functionApp.name
output storageAccountName string = storage.name
output sendRuleName string = sendRule.name
