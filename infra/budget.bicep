// The "monthly-cap" cost budget: $50 a month, emails at 10/50/80/100% of actual spend
// and at 100% of forecast spend.
//
// It lives at SUBSCRIPTION scope, so the GitHub identity (which only has rights on
// rg-porfolio) does not deploy it. CI lints it; you deploy it by hand when it changes,
// from Azure Cloud Shell (see infra/README.md). The alert email is a parameter so no
// address is committed to this public repo.

targetScope = 'subscription'

@description('Budget name.')
param budgetName string = 'monthly-cap'

@description('Monthly amount in the billing currency.')
param amount int = 50

@description('First day of the month the budget started, e.g. 2026-11-01. Must match the existing budget.')
param startDate string

@description('Who gets the alert emails. Passed at deploy time, never committed.')
param contactEmails array

var actualThresholds = [10, 50, 80, 100]

resource budget 'Microsoft.Consumption/budgets@2023-11-01' = {
  name: budgetName
  properties: {
    category: 'Cost'
    amount: amount
    timeGrain: 'Monthly'
    timePeriod: {
      startDate: startDate
    }
    notifications: union(
      toObject(
        actualThresholds,
        t => 'actual-${t}',
        t => {
          enabled: true
          operator: 'GreaterThanOrEqualTo'
          threshold: t
          thresholdType: 'Actual'
          contactEmails: contactEmails
        }
      ),
      {
        'forecast-100': {
          enabled: true
          operator: 'GreaterThanOrEqualTo'
          threshold: 100
          thresholdType: 'Forecasted'
          contactEmails: contactEmails
        }
      }
    )
  }
}
