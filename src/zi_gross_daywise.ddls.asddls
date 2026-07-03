@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Gross Value Day Wise'

define view entity ZI_GROSS_DAYWISE
  as select from I_FinancialStatementHierNode as fi

    left outer join I_JournalEntryItem as ji
      on ji.GLAccount = fi.HierarchyNodeVal
      and ji.Ledger = '0L'
      

{
      key ji.PostingDate,
      key ji.CompanyCode,


@Semantics: { amount : {currencyCode: 'CompanyCodeCurrency'} }
//      sum( ji.AmountInCompanyCodeCurrency ) as GrossAmount,
//sum( abs( ji.AmountInCompanyCodeCurrency ) ) as GrossAmount,
sum(  ji.AmountInCompanyCodeCurrency  ) as GrossAmount,
      ji.CompanyCodeCurrency
}

where
      fi.FinancialStatementHierarchy = 'YBE'
  and ( fi.ParentNode = '08'
     or fi.ParentNode = '012' )

//  and ji.Ledger = '0L'

group by
      ji.PostingDate,
      ji.CompanyCode,
//      fi.HierarchyNodeVal,
       ji.CompanyCodeCurrency
