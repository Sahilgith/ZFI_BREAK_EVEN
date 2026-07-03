@AbapCatalog.viewEnhancementCategory: [#NONE]
@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Company code for lastest'
@Metadata.ignorePropagatedAnnotations: true
define view entity ZI_BE_LATEST
as select from zdb_break_even
{
    key companycode
}
group by companycode
