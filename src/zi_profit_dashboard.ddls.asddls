//@AccessControl.authorizationCheck: #NOT_REQUIRED
//@EndUserText.label: 'Profit Dashboard'
//
//define  view entity ZI_PROFIT_DASHBOARD
//  as select from ZI_GROSS_DAYWISE  as g
//
//    left outer join ZI_47_DAYWISE as c
//      on  g.PostingDate = c.PostingDate
//      and g.CompanyCode = c.CompanyCode
//
//    left outer join ZI_FREIGHT_DAYWISE as f
//      on  g.PostingDate = f.BillingDocumentDate
//      and g.CompanyCode = f.CompanyCode
//
//    left outer join ZI_2123_USER_DEV_C as l
//      on  g.CompanyCode = l.Companycode
//
//{
//      key g.PostingDate,
//      key g.CompanyCode,
//
//      l.Fiscayear,
//      l.Fiscalperiod,
//      
//case l.Fiscalperiod
//     when 1  then 'April'
//     when 2  then 'May'
//     when 3  then 'June'
//     when 4  then 'July'
//     when 5  then 'August'
//     when 6  then 'September'
//     when 7  then 'October'
//     when 8  then 'November'
//     when 9  then 'December'
//     when 10 then 'January'
//     when 11 then 'February'
//     when 12 then 'March'
//     else 'Unknown'
//end as FiscalMonth,
//
//      @Semantics.amount.currencyCode: 'CompanyCodeCurrency'
//      g.GrossAmount,
//      g.CompanyCodeCurrency,
//
//      @Semantics.amount.currencyCode: 'CompanyCodeCurrency'
//      c.Amount as Cogs47,
//
//      @Semantics.amount.currencyCode: 'TransactionCurrency'
//      f.FreightAmount,
//       f.TransactionCurrency,
//
//      @Semantics.amount.currencyCode: 'currencycode'
//      sum( l.Amountinloacalcurr ) as LocalAmount,
//
//      l.currencycode,
//
//      @Semantics.amount.currencyCode: 'CompanyCodeCurrency'
//cast(
//
//      cast(
//          coalesce(
//              cast( g.GrossAmount as abap.dec(23,2) ),
//              cast( 0 as abap.dec(23,2) )
//          )
//      as abap.dec(23,2) )
//
//    -
//
//      cast(
//          coalesce(
//              cast( c.Amount as abap.dec(23,2) ),
//              cast( 0 as abap.dec(23,2) )
//          )
//      as abap.dec(23,2) )
//
//    -
//
//      cast(
//          coalesce(
//              cast( f.FreightAmount as abap.dec(23,2) ),
//              cast( 0 as abap.dec(23,2) )
//          )
//      as abap.dec(23,2) )
//
//    -
//
//      cast(
//          coalesce(
//              cast( sum( l.Amountinloacalcurr ) as abap.dec(23,2) ),
//              cast( 0 as abap.dec(23,2) )
//          )
//      as abap.dec(23,2) )
//
//as abap.dec(23,2) ) as Profit
//
//}
//
//group by
//      g.PostingDate,
//      g.CompanyCode,
//      l.Fiscayear,
//      l.Fiscalperiod,
//      l.currencycode,
//      g.GrossAmount,
//      c.Amount,
//      f.FreightAmount,
//       g.CompanyCodeCurrency,
//       f.TransactionCurrency


@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Profit Dashboard'

define  view entity ZI_PROFIT_DASHBOARD
  as select from ZI_GROSS_DAYWISE  as g

    left outer join ZI_47_DAYWISE as c
      on  g.PostingDate = c.PostingDate
      and g.CompanyCode = c.CompanyCode

    left outer join ZI_FREIGHT_DAYWISE as f
      on  g.PostingDate = f.BillingDocumentDate
      and g.CompanyCode = f.CompanyCode
      
left  outer join I_FiscalCalendarDate as fs
on fs.CalendarDate = c.PostingDate
      and fs.FiscalYearVariant = 'V3'

    left outer join ZI_2123_USER_DEV_C as l
      on  g.CompanyCode = l.Companycode
      and fs.FiscalPeriod = l.Fiscalperiod
       and fs.FiscalYear = l.Fiscayear
       and fs.FiscalYearVariant = 'V3'
       
{
      key g.PostingDate,
      key g.CompanyCode,
       l.Fiscalperiod,
      l.Fiscayear,

      @Semantics.amount.currencyCode: 'CompanyCodeCurrency'
      g.GrossAmount,
      g.CompanyCodeCurrency,

      @Semantics.amount.currencyCode: 'CompanyCodeCurrency'
      c.Amount as Cogs47,

      @Semantics.amount.currencyCode: 'TransactionCurrency'
      f.FreightAmount,
       f.TransactionCurrency,

      @Semantics.amount.currencyCode: 'currencycode'
      sum( l.Amountinloacalcurr ) as LocalAmount,

      l.currencycode,

      @Semantics.amount.currencyCode: 'CompanyCodeCurrency'
cast(

      cast(
          coalesce(
              cast( g.GrossAmount as abap.dec(23,2) ),
              cast( 0 as abap.dec(23,2) )
          )
      as abap.dec(23,2) )

    -

      cast(
          coalesce(
              cast( c.Amount as abap.dec(23,2) ),
              cast( 0 as abap.dec(23,2) )
          )
      as abap.dec(23,2) )

    -

      cast(
          coalesce(
              cast( f.FreightAmount as abap.dec(23,2) ),
              cast( 0 as abap.dec(23,2) )
          )
      as abap.dec(23,2) )

    -

      cast(
          coalesce(
              cast( sum( l.Amountinloacalcurr ) as abap.dec(23,2) ),
              cast( 0 as abap.dec(23,2) )
          )
      as abap.dec(23,2) )

as abap.dec(23,2) ) as Profit

}

group by
      g.PostingDate,
      g.CompanyCode,
      l.Fiscayear,
      l.currencycode,
      g.GrossAmount,
      c.Amount,
      f.FreightAmount,
       g.CompanyCodeCurrency,
       f.TransactionCurrency,
              l.Fiscalperiod



