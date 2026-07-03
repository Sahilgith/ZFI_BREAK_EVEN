@AbapCatalog.viewEnhancementCategory: [#NONE]
@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Interface for main be'
@Metadata.ignorePropagatedAnnotations: true
define root view entity ZI_MAIN_BE 
as select from ZI_GL_COMP  as a
left outer join zdb_break_even_n  as b 
on a.CompanyCode = b.companycode

  
{
    key a.CompanyCode,
    b.base64,
    b.m_ind,
    b.postingdate,
    b.send_mail,
    b.pdf_ind
    
    
}
