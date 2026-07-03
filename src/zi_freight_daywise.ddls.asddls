@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Freight Value Day Wise'

define view entity ZI_FREIGHT_DAYWISE
  as select from I_BillingDocumentItemPrcgElmnt as pr

    inner join I_BillingDocument as bg
      on pr.BillingDocument = bg.BillingDocument

{
      key bg.BillingDocumentDate,
      key bg.CompanyCode,

      @Semantics.amount.currencyCode: 'TransactionCurrency'
      sum( pr.ConditionAmount ) as FreightAmount,

      pr.TransactionCurrency
}

where
     ( pr.ConditionType = 'ZFRB'
    or pr.ConditionType = 'ZKF0'
    or pr.ConditionType = 'ZFMS' )

group by
      bg.BillingDocumentDate,
      bg.CompanyCode,
      pr.TransactionCurrency
