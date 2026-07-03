//@AccessControl.authorizationCheck: #NOT_REQUIRED
//@EndUserText.label: 'GPR Report Month Wise'
//
//
//define view entity ZI_GPR_REPORT
//  with parameters
//    p_exchangeratetype : abap.char(1),
//    p_displaycurrency  : abap.cuky
//
//as select from I_BillingDocumentItemCube(
//                  P_ExchangeRateType : $parameters.p_exchangeratetype,
//                  P_DisplayCurrency  : $parameters.p_displaycurrency
//               ) as b
//
//  
//  inner join I_CalendarDate as cal
//    on cal.CalendarDate = b.BillingDocumentDate
//
//  left outer join ZCOGM as z
//    on z.Billingdocument = b.BillingDocument
//    
//  left outer join I_BillingDocument as bill
//  on bill.BillingDocument = b.BillingDocument
//
//  left outer join I_ProductGroupText_2 as p
//    on  p.ProductGroup = b.ProductGroup
//    and p.Language     = $session.system_language
//    
//    left outer join I_Product as pr
//  on pr.Product = b.Product
//  
//  left outer join I_ExtProdGrpText as exp 
//  on pr.ExternalProductGroup = exp.ExternalProductGroup
//  
////  left outer join I_CustomerSalesArea as csa
////  on csa.Customer            = b.SoldToParty
//// and csa.SalesOrganization   = b.SalesOrganization
//// and csa.DistributionChannel = b.DistributionChannel
//// and csa.Division            = b.Division
////
////left outer join I_SalesOfficeText as sot
////  on sot.SalesOffice = csa.SalesOffice
//// and sot.Language    = $session.system_language
//
//{
//      key cal.CalendarYear  as FiscalYear,
//      key cal.CalendarMonth as FiscalMonth,
////      key b.ProductGroup,
////
////      p.ProductGroupText,
//   key pr.ExternalProductGroup,
//   key bill.CompanyCode,
//   
////   key csa.SalesOffice,
////sot.SalesOfficeName,
////   
//   exp.ExternalProductGroupName,
//
//      b.DisplayCurrency,
//
//      @Semantics.amount.currencyCode: 'DisplayCurrency'
//      sum(
//        cast( b.NetAmountInDisplayCurrency as abap.dec(15,2) )
//      ) as NetAmount,
//
//      @Semantics.amount.currencyCode: 'DisplayCurrency'
//      sum(
//        cast(
//          coalesce( z.Cogm, cast( 0 as abap.dec(15,2) ) )
//          as abap.dec(15,2)
//        )
//      ) as COGM,
//
//      @Semantics.amount.currencyCode: 'DisplayCurrency'
//      sum(
//        cast(
//          coalesce( z.Freight, cast( 0 as abap.dec(15,2) ) )
//          as abap.dec(15,2)
//        )
//      ) as Freight,
//
//      cast(
//        case
//
//          when sum(
//                 cast( b.NetAmountInDisplayCurrency as abap.dec(15,2) )
//               ) = 0
//          then cast( 0 as abap.dec(15,2) )
//
//          else
//
//            (
//              (
//                sum(
//                  cast( b.NetAmountInDisplayCurrency as abap.dec(15,2) )
//                )
//                -
//                sum(
//                  cast(
//                    coalesce( z.Cogm, cast( 0 as abap.dec(15,2) ) )
//                    as abap.dec(15,2)
//                  )
//                )
//                -
//                sum(
//                  cast(
//                    coalesce( z.Freight, cast( 0 as abap.dec(15,2) ) )
//                    as abap.dec(15,2)
//                  )
//                )
//              )
//              * 100
//            )
//            /
//            sum(
//              cast( b.NetAmountInDisplayCurrency as abap.dec(15,2) )
//            )
//
//        end
//      as abap.dec(15,2) ) as GPR
//
//}
//where
//      b.DistributionChannel = '10'
//   or b.DistributionChannel = '20'
//   or b.DistributionChannel = '30'
//
//group by
//      cal.CalendarYear,
//      cal.CalendarMonth,
//      exp.ExternalProductGroupName,
////      b.ProductGroup,
////      p.ProductGroupText,
//pr.ExternalProductGroup, 
////csa.SalesOffice,
////sot.SalesOfficeName,
//    bill.CompanyCode,
//      b.DisplayCurrency;



@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'GPR Report Month Wise'


define view entity ZI_GPR_REPORT
  with parameters
    p_exchangeratetype : abap.char(1),
    p_displaycurrency  : abap.cuky

as select from I_BillingDocumentItemCube(
                  P_ExchangeRateType : $parameters.p_exchangeratetype,
                  P_DisplayCurrency  : $parameters.p_displaycurrency
               ) as b

  inner join I_CalendarDate as cal
    on cal.CalendarDate = b.BillingDocumentDate

  left outer join ZCOGM as z
    on z.Billingdocument = b.BillingDocument

  left outer join I_BillingDocument as bill
    on bill.BillingDocument = b.BillingDocument

  left outer join I_ProductGroupText_2 as p
    on  p.ProductGroup = b.ProductGroup
    and p.Language     = $session.system_language

  left outer join I_Product as pr
    on pr.Product = b.Product

  left outer join I_ExtProdGrpText as exp
    on pr.ExternalProductGroup = exp.ExternalProductGroup

  left outer join Z_YSD24_n as profit
    on  profit.ExternalProductGroup = pr.ExternalProductGroup
    and profit.SalesOrganization    = b.SalesOrganization
    and profit.DistributionChannel  = b.DistributionChannel

{
      key cal.CalendarYear  as FiscalYear,
      key cal.CalendarMonth as FiscalMonth,
      key pr.ExternalProductGroup,
      key bill.CompanyCode,

      exp.ExternalProductGroupName,

      b.DisplayCurrency,

      @Semantics.amount.currencyCode: 'DisplayCurrency'
      sum(
        cast( b.NetAmountInDisplayCurrency as abap.dec(15,2) )
      ) as NetAmount,

      @Semantics.amount.currencyCode: 'DisplayCurrency'
      sum(
        cast(
          coalesce( z.Cogm, cast( 0 as abap.dec(15,2) ) )
          as abap.dec(15,2)
        )
      ) as COGM,

      @Semantics.amount.currencyCode: 'DisplayCurrency'
      sum(
        cast(
          coalesce( z.Freight, cast( 0 as abap.dec(15,2) ) )
          as abap.dec(15,2)
        )
      ) as Freight,

      @Semantics.amount.currencyCode: 'DisplayCurrency'
      sum(
        cast(
          coalesce( profit.TotalProfitValue, cast( 0 as abap.dec(15,2) ) )
          as abap.dec(15,2)
        )
      ) as Profit,

      cast(
        case
          when sum(
                 cast( b.NetAmountInDisplayCurrency as abap.dec(15,2) )
               ) = 0
          then cast( 0 as abap.dec(15,2) )

          else
            (
              sum(
                cast(
                  coalesce( profit.TotalProfitValue, cast( 0 as abap.dec(15,2) ) )
                  as abap.dec(15,2)
                )
              ) * 100
            )
            /
            sum(
              cast( b.NetAmountInDisplayCurrency as abap.dec(15,2) )
            )

        end
      as abap.dec(15,2) ) as GPR

}
where
      b.DistributionChannel = '10'
   or b.DistributionChannel = '20'
   or b.DistributionChannel = '30'

group by
      cal.CalendarYear,
      cal.CalendarMonth,
      exp.ExternalProductGroupName,
      pr.ExternalProductGroup,
      bill.CompanyCode,
      b.DisplayCurrency;
