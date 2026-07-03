@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Base Aggregation for Profitability'
define view entity ZYSD24_COPY as select from I_BillingDocumentItem as BillItem
join I_BillingDocument as BillHeader on BillItem.BillingDocument = BillHeader.BillingDocument
left outer join I_Customer as Customer on BillHeader.SoldToParty = Customer.Customer
left outer join I_CompanyCode as CompCode on BillHeader.CompanyCode = CompCode.CompanyCode

// 1. MAIN ITEM LINK
left outer join I_BillingDocumentItem as MainItem
  on  BillItem.BillingDocument = MainItem.BillingDocument
  and BillItem.HigherLevelItem = MainItem.BillingDocumentItem

// 2. PRICING 
left outer join Z_PRCG as Pricing 
  on BillItem.BillingDocument = Pricing.BillingDocument 
  and BillItem.BillingDocumentItem = Pricing.BillingDocumentItem

left outer join Z_PRCG as MainPricing 
  on MainItem.BillingDocument = MainPricing.BillingDocument 
  and MainItem.BillingDocumentItem = MainPricing.BillingDocumentItem

// 3. DELIVERY MAIN
left outer join I_DeliveryDocumentItem as DeliveryMain
  on  BillItem.ReferenceSDDocument = DeliveryMain.DeliveryDocument
  and BillItem.ReferenceSDDocumentItem = DeliveryMain.DeliveryDocumentItem

// 4. DELIVERY SPLIT
left outer join I_DeliveryDocumentItem as DeliverySplit
  on  BillItem.ReferenceSDDocument = DeliverySplit.DeliveryDocument
  and BillItem.ReferenceSDDocumentItem = DeliverySplit.HigherLvlItmOfBatSpltItm
  and DeliverySplit.Batch <> ''

// 4b. BILLING SUB-ITEM BRIDGE
left outer join I_BillingDocumentItem as SubBillItem
  on  SubBillItem.BillingDocument = BillItem.BillingDocument
  and SubBillItem.ReferenceSDDocument = DeliverySplit.DeliveryDocument
  and SubBillItem.ReferenceSDDocumentItem = DeliverySplit.DeliveryDocumentItem

// 5. COGM SPLIT
left outer join ztb_cogm as CostingSplit 
  on  CostingSplit.billingdocument = SubBillItem.BillingDocument
  and CostingSplit.billingdocumentitem = SubBillItem.BillingDocumentItem

// 6. COGM MAIN
left outer join ztb_cogm as CostingMain 
  on  BillItem.BillingDocument = CostingMain.billingdocument
  and BillItem.BillingDocumentItem = CostingMain.billingdocumentitem

// 7. MAIN COGM
left outer join ztb_cogm as MainCosting 
  on  MainItem.BillingDocument = MainCosting.billingdocument
  and MainItem.BillingDocumentItem = MainCosting.billingdocumentitem

// 8. DIRECT CUSTOMER MASTER LINK 
left outer join I_CustomerSalesArea as CustSalesArea
  on  CustSalesArea.Customer            = BillHeader.SoldToParty
  and CustSalesArea.SalesOrganization   = BillHeader.SalesOrganization
  and CustSalesArea.DistributionChannel = BillHeader.DistributionChannel
  and CustSalesArea.Division            = BillItem.Division

// 9. ALL TEXT JOINS
left outer join I_SalesOfficeText as SalesOfficeText 
  on  CustSalesArea.SalesOffice = SalesOfficeText.SalesOffice 
  and SalesOfficeText.Language = $session.system_language

left outer join I_SalesGroupText as SalesGroupText 
  on  CustSalesArea.SalesGroup = SalesGroupText.SalesGroup 
  and SalesGroupText.Language = $session.system_language

left outer join I_ProductGroupText_2 as ProductGroupText 
  on  BillItem.ProductGroup = ProductGroupText.ProductGroup 
  and ProductGroupText.Language = $session.system_language

left outer join I_Product as ProductData 
  on BillItem.Product = ProductData.Product

left outer join I_DistributionChannelText as DistChannelText
  on  BillHeader.DistributionChannel = DistChannelText.DistributionChannel
  and DistChannelText.Language = $session.system_language

left outer join I_DivisionText as DivisionText
  on  BillItem.Division = DivisionText.Division
  and DivisionText.Language = $session.system_language

left outer join I_ExtProdGrpText as epgt 
  on  epgt.ExternalProductGroup = ProductData.ExternalProductGroup 
  and epgt.Language = $session.system_language

left outer join I_BillingDocumentTypeText as BillDocText
  on  BillHeader.BillingDocumentType = BillDocText.BillingDocumentType
  and BillDocText.Language = $session.system_language
  
  left outer join zdb_cogm_be_up as CogmFallbackSplit
  on  CogmFallbackSplit.plant    = BillItem.Plant
  and CogmFallbackSplit.material = BillItem.Product
  and CogmFallbackSplit.batch    = DeliverySplit.Batch

// 7c. COGM FALLBACK TABLE - Item level
left outer join zdb_cogm_be_up as CogmFallbackMain
  on  CogmFallbackMain.plant    = BillItem.Plant
  and CogmFallbackMain.material = BillItem.Product
  and CogmFallbackMain.batch    = BillItem.Batch
  
  
  
{

  key BillItem.BillingDocument as InvoiceNumber,
  key BillItem.BillingDocumentItem as InvoiceItem,

  key case when DeliverySplit.DeliveryDocumentItem is not initial 
           then DeliverySplit.DeliveryDocumentItem 
           else cast( '000000' as abap.numc(6) ) end as SplitItemKey,

  BillHeader.BillingDocumentDate as InvoiceDate,
  BillHeader.SalesOrganization as SalesOrganization,
  BillHeader.BillingDocumentType,
  
  BillHeader.SoldToParty as CustomerNumber,
  Customer.CustomerName as CustomerName,
  Customer.CityName as City,
  BillItem.Plant as Plant,
  BillItem.Product as Product,
  coalesce(BillItem.ProductGroup, MainItem.ProductGroup) as ProductGroup,
  coalesce(BillItem.BillingDocumentItemText, MainItem.BillingDocumentItemText) as Description,

  BillHeader.DistributionChannel,
  BillItem.Division,
  CustSalesArea.SalesOffice,
  CustSalesArea.SalesGroup,
  ProductData.ExternalProductGroup,

  // 🟢 ALL TEXT FIELDS 
  max(SalesOfficeText.SalesOfficeName) as SalesOfficeName,
  max(SalesGroupText.SalesGroupName) as SalesGroupName,
  max(ProductGroupText.ProductGroupName) as ProductGroupName,
  max(DistChannelText.DistributionChannelName) as DistributionChannelName,
  max(DivisionText.DivisionName) as DivisionName,
  max(epgt.ExternalProductGroupName) as ExternalProductGroupName,
  max(BillDocText.BillingDocumentTypeName) as BillingDocumentTypeName,

  case when DeliverySplit.Batch <> '' then DeliverySplit.Batch
       when CostingSplit.batch <> '' then CostingSplit.batch
       when CostingMain.batch <> '' then CostingMain.batch
       when DeliveryMain.Batch <> '' then DeliveryMain.Batch
       else BillItem.Batch end as BatchNumber,

  coalesce(BillItem.BillingQuantityUnit, MainItem.BillingQuantityUnit) as UnitOfMeasure,
  BillHeader.TransactionCurrency as DocumentCurrency,
  CompCode.Currency as CompanyCodeCurrency,
  coalesce(BillItem.BaseUnit, MainItem.BaseUnit) as MaterialBaseUnit,

  @Semantics.quantity.unitOfMeasure: 'UnitOfMeasure'
  max( case when DeliverySplit.ActualDeliveryQuantity > 0 then DeliverySplit.ActualDeliveryQuantity
            when BillItem.BillingQuantity > 0 then BillItem.BillingQuantity
            else coalesce(DeliveryMain.ActualDeliveryQuantity, cast(0 as abap.quan(13,3))) end ) as FinalQuantity,

// 🟢 EXPORT LOGIC FOR EXACT NET AMOUNT (Fixed CURR to DEC casting)
  @Semantics.amount.currencyCode: 'CompanyCodeCurrency'
  max( case 
         when DeliverySplit.ActualDeliveryQuantity > 0 and BillItem.BillingQuantity > 0
           then cast( ( case when BillHeader.TransactionCurrency = CompCode.Currency 
                             then cast(BillItem.NetAmount as abap.dec(15,2)) 
                             else cast( cast(BillItem.NetAmount as abap.dec(15,2)) * cast(BillHeader.AccountingExchangeRate as abap.dec(15,5)) as abap.dec(15,2) ) end ) 
                      / cast(BillItem.BillingQuantity as abap.dec(15,3)) * cast(DeliverySplit.ActualDeliveryQuantity as abap.dec(15,3)) as abap.dec(23,2) )
           
         when BillItem.HigherLevelItem is not initial and MainItem.BillingQuantity > 0
           then cast( ( case when BillHeader.TransactionCurrency = CompCode.Currency 
                             then cast(MainItem.NetAmount as abap.dec(15,2)) 
                             else cast( cast(MainItem.NetAmount as abap.dec(15,2)) * cast(BillHeader.AccountingExchangeRate as abap.dec(15,5)) as abap.dec(15,2) ) end ) 
                      / cast(MainItem.BillingQuantity as abap.dec(15,3)) * coalesce(cast(DeliveryMain.ActualDeliveryQuantity as abap.dec(15,3)), 0) as abap.dec(23,2) )
             
         else cast( case when BillHeader.TransactionCurrency = CompCode.Currency 
                         then cast(BillItem.NetAmount as abap.dec(15,2)) 
                         else cast( cast(BillItem.NetAmount as abap.dec(15,2)) * cast(BillHeader.AccountingExchangeRate as abap.dec(15,5)) as abap.dec(15,2) ) end as abap.dec(23,2) )
       end ) as FinalNetAmount,
  // 🟢 ASSESSABLE VALUE
  @Semantics.amount.currencyCode: 'CompanyCodeCurrency'
  max( case 
         when DeliverySplit.ActualDeliveryQuantity > 0 and BillItem.BillingQuantity > 0
           then cast( ( coalesce(Pricing.ConvertedTotalAmount, 0) / cast(BillItem.BillingQuantity as abap.dec(15,3)) ) * cast(DeliverySplit.ActualDeliveryQuantity as abap.dec(15,3)) as abap.dec(23,2) )
             
         when BillItem.HigherLevelItem is not initial and MainItem.BillingQuantity > 0
           then cast( ( coalesce(MainPricing.ConvertedTotalAmount, 0) / cast(MainItem.BillingQuantity as abap.dec(15,3)) ) * coalesce(cast(DeliveryMain.ActualDeliveryQuantity as abap.dec(15,3)), 0) as abap.dec(23,2) )
             
         else cast( coalesce(Pricing.ConvertedTotalAmount, 0) as abap.dec(23,2) )
       end ) as FinalAssessableValue,

  // 🟢 ZFMS VALUE
  @Semantics.amount.currencyCode: 'CompanyCodeCurrency'
  max( case 
         when DeliverySplit.ActualDeliveryQuantity > 0 and BillItem.BillingQuantity > 0
           then cast( ( coalesce(Pricing.ConvertedFMSAmount, 0) / cast(BillItem.BillingQuantity as abap.dec(15,3)) ) * cast(DeliverySplit.ActualDeliveryQuantity as abap.dec(15,3)) as abap.dec(23,2) )
             
         when BillItem.HigherLevelItem is not initial and MainItem.BillingQuantity > 0
           then cast( ( coalesce(MainPricing.ConvertedFMSAmount, 0) / cast(MainItem.BillingQuantity as abap.dec(15,3)) ) * coalesce(cast(DeliveryMain.ActualDeliveryQuantity as abap.dec(15,3)), 0) as abap.dec(23,2) )
             
         else cast( coalesce(Pricing.ConvertedFMSAmount, 0) as abap.dec(23,2) )
       end ) as FinalFMSAmount,

  @Semantics.amount.currencyCode: 'CompanyCodeCurrency'
  max( coalesce(CostingSplit.freight, coalesce(CostingMain.freight, coalesce(MainCosting.freight, 0))) ) as UnitFreight,

@Semantics.amount.currencyCode: 'CompanyCodeCurrency'
max( coalesce(
       case when CostingSplit.cogm <> 0 then CostingSplit.cogm end,
     coalesce(
       case when CostingMain.cogm <> 0 then CostingMain.cogm end,
     coalesce(
       case when MainCosting.cogm <> 0 then MainCosting.cogm end,
     coalesce(CogmFallbackSplit.cogm,
     coalesce(CogmFallbackMain.cogm, 0))))) ) as UnitCOGM,

  @Semantics.amount.currencyCode: 'CompanyCodeCurrency'
  max( coalesce(CostingSplit.rmcost, coalesce(CostingMain.rmcost, coalesce(MainCosting.rmcost, 0))) ) as UnitRMCost,

  @Semantics.amount.currencyCode: 'CompanyCodeCurrency'
  max( coalesce(CostingSplit.scrap, coalesce(CostingMain.scrap, coalesce(MainCosting.scrap, 0))) ) as UnitScrap,

  @Semantics.amount.currencyCode: 'CompanyCodeCurrency'
  max( coalesce(CostingSplit.overhead, coalesce(CostingMain.overhead, coalesce(MainCosting.overhead, 0))) ) as UnitOverhead,

  @Semantics.amount.currencyCode: 'CompanyCodeCurrency'
  max( coalesce(CostingSplit.fixedoverhead, coalesce(CostingMain.fixedoverhead, coalesce(MainCosting.fixedoverhead, 0))) ) as UnitFixedOverhead,

  @Semantics.amount.currencyCode: 'CompanyCodeCurrency'
  max( coalesce(CostingSplit.labour, coalesce(CostingMain.labour, coalesce(MainCosting.labour, 0))) ) as UnitLabour,

  @Semantics.amount.currencyCode: 'CompanyCodeCurrency'
  max( coalesce(CostingSplit.aux_power, coalesce(CostingMain.aux_power, coalesce(MainCosting.aux_power, 0))) ) as UnitAuxPower,

  @Semantics.amount.currencyCode: 'CompanyCodeCurrency'
  max( coalesce(CostingSplit.power, coalesce(CostingMain.power, coalesce(MainCosting.power, 0))) ) as UnitPower,

  @Semantics.amount.currencyCode: 'CompanyCodeCurrency'
  max( coalesce(CostingSplit.variableoverhead, coalesce(CostingMain.variableoverhead, coalesce(MainCosting.variableoverhead, 0))) ) as UnitVarOverhead

}
where BillHeader.BillingDocumentType <> 'S1'
  and BillHeader.BillingDocumentType <> 'S2'
  and BillHeader.BillingDocumentIsCancelled = ''
  and BillItem.NetAmount <> 0 
  and BillHeader.DistributionChannel <> '40'
  
  // 🟢 BYPASS LOGIC: Standard invoices must have batches, but G2, L2, and CBRE skip the check entirely!
  and ( 
        ( DeliveryMain.HigherLvlItmOfBatSpltItm is initial and 
          ( BillItem.Batch <> '' or DeliveryMain.Batch <> '' or DeliverySplit.Batch <> '' or CostingMain.batch <> '' or CostingSplit.batch <> '' ) 
        )
        or BillHeader.BillingDocumentType = 'CBRE' 
        or BillHeader.BillingDocumentType = 'G2' 
        or BillHeader.BillingDocumentType = 'L2'
      )

group by
  BillItem.BillingDocument,
  BillItem.BillingDocumentItem,
  DeliverySplit.DeliveryDocumentItem, 
  BillHeader.BillingDocumentDate,
  BillHeader.TransactionCurrency,
  BillHeader.SalesOrganization,
  BillHeader.BillingDocumentType,
  BillHeader.SoldToParty,
  BillHeader.CompanyCode,
  Customer.CustomerName,
  Customer.CityName,
  BillItem.Plant,
  BillItem.Product,
  BillItem.ProductGroup,
  MainItem.ProductGroup,
  BillItem.BillingDocumentItemText,
  MainItem.BillingDocumentItemText,
  BillItem.Batch,
  DeliverySplit.Batch,
  CostingSplit.batch,
  CostingMain.batch,
  DeliveryMain.Batch,
  BillItem.HigherLevelItem,
  BillItem.BillingQuantityUnit,
  MainItem.BillingQuantityUnit,
  CompCode.Currency,
  BillItem.BaseUnit,
  MainItem.BaseUnit,
  BillHeader.DistributionChannel,
  BillItem.Division,
  CustSalesArea.SalesOffice,
  CustSalesArea.SalesGroup,
  ProductData.ExternalProductGroup,
  CostingSplit.cogm ,
  CogmFallbackSplit.cogm,
  CogmFallbackSplit.material,
  CogmFallbackSplit.batch
