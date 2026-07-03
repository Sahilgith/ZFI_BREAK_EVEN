@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: '47 Value Day Wise'

define  view entity ZI_47_DAYWISE
  as select from I_FinancialStatementHierNode as fi

    inner join I_JournalEntryItem as ji
      on ji.GLAccount = fi.HierarchyNodeVal

{
      key ji.PostingDate,
      key ji.CompanyCode,

      @Semantics.amount.currencyCode: 'CompanyCodeCurrency'
      sum( ji.AmountInCompanyCodeCurrency ) as Amount,

      ji.CompanyCodeCurrency
}

where
      fi.FinancialStatementHierarchy = 'YBE'

  and ( fi.ParentNode = '011'
     or fi.ParentNode = '09' )

  and ji.Ledger = '0L'

group by
      ji.PostingDate,
      ji.CompanyCode,
      ji.CompanyCodeCurrency
