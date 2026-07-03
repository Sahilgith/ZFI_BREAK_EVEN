@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Consumption for Break even'
@Metadata.ignorePropagatedAnnotations: true
@UI.headerInfo:{
    typeName: 'Break Even Report',
    typeNamePlural: 'Break Even Report',
    title:{ type: #STANDARD, value: 'CompanyCode' } }

define root  view entity ZC_MAIN_BE 
as projection on ZI_MAIN_BE 
{
 @UI.facet: [{ id : 'CompanyCode',
  purpose: #STANDARD,
  type: #IDENTIFICATION_REFERENCE,
  label: 'Requisition slip',
   position: 10 }]
   
      @Consumption.filter: { mandatory:true }
      @UI.lineItem:       [{ position: 10, label: 'CompanyCode' },{ type: #FOR_ACTION , dataAction: 'ZPRINT', label: 'Generate Print'},
      { type: #FOR_ACTION , dataAction: 'ZSENDMAIL', label: 'Send Mail'}]
      @UI.identification: [{ position: 10, label: 'CompanyCode' }]
      @UI.selectionField: [{ position: 10 }]
    key CompanyCode,
//      @UI.lineItem:       [{ position: 20, label: 'PostingDate' }]
//      @UI.identification: [{ position: 20, label: 'PostingDate' }]
//    @UI.selectionField: [{ position: 20 }]
//       @Consumption.filter: { mandatory:true }
//     PostingDate,
    base64,
    m_ind,
    pdf_ind,
    postingdate
}
