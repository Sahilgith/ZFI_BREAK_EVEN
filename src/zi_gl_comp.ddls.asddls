@AbapCatalog.viewEnhancementCategory: [#NONE]
@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Interface for company code'
@Metadata.ignorePropagatedAnnotations: true
define root view entity ZI_GL_COMP 
as select from I_JournalEntryItem as a

left outer join zdb_break_even as b
on b.companycode = a.CompanyCode
{
    key a.CompanyCode 
//      key a.PostingDate
}

group by a.CompanyCode
