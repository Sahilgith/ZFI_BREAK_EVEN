CLASS zcl_break_even DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC .

  PUBLIC SECTION.
    METHODS get_pdf_64
      IMPORTING
        VALUE(io_companycode) TYPE i_journalentryitem-companycode
*         value(io_post)      type budat
      RETURNING
        VALUE(pdf_64)         TYPE string.


    METHODS escape_xml
      IMPORTING
        iv_in         TYPE any
      RETURNING
        VALUE(rv_out) TYPE string.

    METHODS constructor
      IMPORTING
        iv_date TYPE zdb_break_even_n-postingdate OPTIONAL.

  PROTECTED SECTION.
  PRIVATE SECTION.
    METHODS build_xml
      IMPORTING
        VALUE(io_companycode) TYPE i_journalentryitem-companycode
*          value(io_post)      type budat
      RETURNING
        VALUE(rv_xml)         TYPE string.

    DATA : mv_date TYPE zdb_break_even_n-postingdate.


ENDCLASS.



CLASS zcl_break_even IMPLEMENTATION.


  METHOD escape_xml.

    rv_out = |{ iv_in }|.   " explicit conversion to STRING

    IF rv_out IS INITIAL.
      RETURN.
    ENDIF.

    " Replace must be done in order to avoid double-escaping
    REPLACE ALL OCCURRENCES OF '&' IN rv_out WITH '&amp;'.
    REPLACE ALL OCCURRENCES OF '<' IN rv_out WITH '&lt;'.
    REPLACE ALL OCCURRENCES OF '>' IN rv_out WITH '&gt;'.
    REPLACE ALL OCCURRENCES OF '"' IN rv_out WITH '&quot;'.

  ENDMETHOD.


  METHOD get_pdf_64.

    DATA(lv_xml) = build_xml(

                          io_companycode = io_companycode
                          ).  " io_post = io_post



    IF lv_xml IS INITIAL.
      RETURN.
    ENDIF.

    CALL METHOD zadobe_call=>getpdf
      EXPORTING
        template = 'ZFI_BREAK/ZFI_BREAK'
        xmldata  = lv_xml
      RECEIVING
        result   = DATA(lv_result).



    IF lv_result IS NOT INITIAL.
      pdf_64 = lv_result.
    ENDIF.

  ENDMETHOD.                                             "#EC CI_VALPAR


  METHOD constructor.

    mv_date = iv_date.

  ENDMETHOD.


  METHOD build_xml.

    DATA: lv_today        TYPE d,
          lv_first_day    TYPE d,
          lv_fiscayear    TYPE i_fiscalcalendardate-fiscalyear,
          lv_fiscalperiod TYPE i_fiscalcalendardate-fiscalperiod,
          lv_today_txt    TYPE string,
          lv_first_txt    TYPE string.

*  lv_today = cl_abap_context_info=>get_system_date( ).
    lv_today  = mv_date.


    lv_first_day =  mv_date.
    lv_first_day+6(2) = '01'.

    lv_today_txt  = |{ lv_today+6(2) }.{ lv_today+4(2) }.{ lv_today(4) }|.
    lv_first_txt  = |{ lv_first_day+6(2) }.{ lv_first_day+4(2) }.{ lv_first_day(4) }|.

    "--------------------------------------------------------
    " Derive Fiscal Year and Period using V3 Variant
    "--------------------------------------------------------
    SELECT SINGLE fiscalyear,
                  fiscalperiod
      FROM i_fiscalcalendardate
      WHERE fiscalyearvariant = 'V3'
        AND calendardate      = @lv_today
      INTO (@lv_fiscayear, @lv_fiscalperiod).

    IF sy-subrc <> 0.
      " Optional: Handle the edge case where the fiscal calendar isn't generated
      CLEAR: lv_fiscayear, lv_fiscalperiod.
    ENDIF.


    TYPES: BEGIN OF ty_fiscal_data,
             fiscalperiod TYPE n LENGTH 4,
             total_amount TYPE p LENGTH 16 DECIMALS 2,
           END OF ty_fiscal_data.

*DATA: lt_fiscal_data TYPE TABLE OF ty_fiscal_data,
*      ls_fiscal_data TYPE ty_fiscal_data.

    " The 3 Output Variables
    DATA: lv_without_freight TYPE p LENGTH 16 DECIMALS 2,
          lv_fiscal_lowest   TYPE p LENGTH 16 DECIMALS 2,
          lv_fiscal_average  TYPE p LENGTH 16 DECIMALS 2.

    DATA: lv_month_count   TYPE i,
          lv_lowest_period TYPE string.

    DATA(lv_date) = cl_abap_context_info=>get_system_date( ).
    DATA(lv_fisc_year) = CONV gjahr( lv_date+0(4) ).

    DATA: lv_fisc_period TYPE string,
          lv_cal_month   TYPE i.

    lv_cal_month = CONV i( lv_today+4(2) ).  " calendar month number

    " Convert calendar month to fiscal period (April = period 1)
    IF lv_cal_month >= 4.
      lv_fisc_period =   lv_cal_month - 3 .   " Apr=1, May=2 ... Mar=12
    ELSE.
      lv_fisc_period = lv_cal_month + 9.   " Jan=10, Feb=11, Mar=12
    ENDIF.


    DATA: lv_sum_upto_period TYPE p LENGTH 16 DECIMALS 2.


    SELECT SUM( amountinloacalcurr )
      FROM zi_2123_user_dev_c
      WHERE companycode  = @io_companycode
        AND fiscayear    = @lv_fisc_year
        AND fiscalperiod <= @lv_fisc_period   " ✅ period 1 and 2 if current = 2
      INTO @lv_sum_upto_period.



    SELECT
        SUM( amountinloacalcurr )
      FROM zi_2123_user_dev_c
      WHERE companycode = @io_companycode
        AND fiscalperiod   = @lv_fisc_period
      INTO @lv_without_freight.


    SELECT
      fiscalperiod ,
      SUM( amountinloacalcurr ) AS total_amount
    FROM zi_2123_user_dev_c
    WHERE companycode = @io_companycode
      AND fiscayear   = @lv_fisc_year
    GROUP BY fiscalperiod
    INTO TABLE @DATA(it_fisy).




    DATA:
      lv_fiscal_highest TYPE p LENGTH 16 DECIMALS 2,
      lv_highest_period TYPE p LENGTH 16 DECIMALS 2.

    lv_month_count = lines( it_fisy ).
    IF lv_month_count > 0.

      lv_fiscal_lowest  = 999999999999.
      lv_fiscal_highest = 0.

      LOOP AT it_fisy INTO DATA(ls_fiscal_data).

        " Compare for Lowest Month
        IF ls_fiscal_data-total_amount < lv_fiscal_lowest.
          lv_fiscal_lowest = ls_fiscal_data-total_amount.
          lv_lowest_period = ls_fiscal_data-fiscalperiod.
        ENDIF.

        " Compare for Highest Month
        IF ls_fiscal_data-total_amount > lv_fiscal_highest.
          lv_fiscal_highest = ls_fiscal_data-total_amount.
          lv_highest_period = ls_fiscal_data-fiscalperiod.
        ENDIF.

      ENDLOOP.

**  lv_fiscal_average = lv_without_freight / lv_month_count.

      IF lv_fisc_period > 0.
        lv_fiscal_average = lv_sum_upto_period / lv_fisc_period.
      ELSE.
        CLEAR lv_fiscal_average.
      ENDIF.


    ELSE.
      CLEAR: lv_fiscal_lowest,
             lv_fiscal_highest,
             lv_fiscal_average.
    ENDIF.

    SELECT *
    FROM i_financialstatementhiernode
    WHERE financialstatementhierarchy = 'MPM'
     AND parentnode IN ( '039', '040', '041', '045', '046', '047', '049', '050' )
    INTO TABLE @DATA(it_fin).

    DATA:
      lt_gl     TYPE TABLE OF i_journalentryitem-glaccount,
      lv_total  TYPE i_journalentryitem-debitamountintranscrcy,
      lv_total2 TYPE i_journalentryitem-debitamountintranscrcy.


    LOOP AT it_fin INTO DATA(ls_fin).

      DATA lv_gl TYPE i_journalentryitem-glaccount.

      lv_gl = ls_fin-hierarchynodeval.

      " add leading zeros (ALPHA conversion)
      lv_gl = |{ lv_gl ALPHA = IN }|.

      APPEND lv_gl TO lt_gl.

    ENDLOOP.

    DELETE ADJACENT DUPLICATES FROM lt_gl.               "#EC CI_SORTED

    IF it_fin IS NOT INITIAL.

      SELECT amountincompanycodecurrency
       FROM i_journalentryitem
       FOR ALL ENTRIES IN @lt_gl
       WHERE companycode = @io_companycode
         AND ledger      = '0L'
         AND glaccount   = @lt_gl-table_line
            AND postingdate BETWEEN @lv_first_day AND @lv_today
       INTO TABLE @DATA(lt_journal).


      " Step 2: calculate sum in ABAP
      lv_total =
        REDUCE i_journalentryitem-amountincompanycodecurrency(
          INIT total = 0
          FOR ls_journal IN lt_journal
          NEXT total = total + ls_journal-amountincompanycodecurrency
        ).

    ENDIF.

    DATA:
      lv_year_start TYPE d,
      lv_total_fy   TYPE i_journalentryitem-debitamountintranscrcy,
      lv_fiscal_avg TYPE p LENGTH 16 DECIMALS 2,
      lv_month      TYPE i,
      lv_fy_month   TYPE i.

    lv_month = lv_today+4(2).   " month number
    DATA(lv_year) = lv_today(4).

    IF lv_month < 4.
      lv_year = lv_year - 1.
    ENDIF.

    lv_year_start = |{ lv_today(4) }0101|.

    IF lv_month >= 4.
      lv_fy_month = lv_month - 3.
    ELSE.
      lv_fy_month = lv_month + 9.
    ENDIF.


    IF lt_gl IS NOT INITIAL.

      SELECT amountincompanycodecurrency,
      postingdate
      FROM i_journalentryitem
      FOR ALL ENTRIES IN @lt_gl
      WHERE companycode = @io_companycode
        AND ledger      = '0L'
        AND glaccount   = @lt_gl-table_line
        AND postingdate BETWEEN @lv_year_start AND @lv_today
      INTO TABLE @DATA(lt_journal_fy).

      lv_total_fy =
        REDUCE i_journalentryitem-amountincompanycodecurrency(
          INIT total = 0
          FOR ls_journal2 IN lt_journal_fy
          NEXT total = total + ls_journal2-amountincompanycodecurrency
        ).

      " Fiscal Average
      lv_fiscal_avg = lv_total_fy / lv_fy_month.

    ENDIF.

    TYPES: BEGIN OF ty_month_sum,
             year   TYPE n LENGTH 4,
             month  TYPE n LENGTH 2,
             amount TYPE i_journalentryitem-amountincompanycodecurrency,
           END OF ty_month_sum.

    DATA: lt_month_sum TYPE TABLE OF ty_month_sum,
          ls_month_sum TYPE ty_month_sum.

    FIELD-SYMBOLS: <fs_month> TYPE ty_month_sum.

    LOOP AT lt_journal_fy INTO DATA(ls_journal1).

      DATA(lv_year_m)  = ls_journal1-postingdate(4).
      DATA(lv_month_m) = ls_journal1-postingdate+4(2).

      READ TABLE lt_month_sum ASSIGNING <fs_month>
      WITH KEY year = lv_year_m month = lv_month_m.

      IF sy-subrc = 0.
        <fs_month>-amount =
          <fs_month>-amount + ls_journal1-amountincompanycodecurrency.
      ELSE.
        ls_month_sum-year  = lv_year_m.
        ls_month_sum-month = lv_month_m.
        ls_month_sum-amount = ls_journal1-amountincompanycodecurrency.

        APPEND ls_month_sum TO lt_month_sum.
      ENDIF.

    ENDLOOP.

    DATA: lv_lowest_amt   TYPE i_journalentryitem-amountincompanycodecurrency,
          lv_lowest_month TYPE string.

    SORT lt_month_sum BY amount ASCENDING.

    READ TABLE lt_month_sum INTO DATA(ls_lowest) INDEX 1.

    IF sy-subrc = 0.

      lv_lowest_amt = ls_lowest-amount.

      lv_lowest_month =
        |01.{ ls_lowest-month }.{ ls_lowest-year }|.

    ENDIF.


*
*  select *
*  from i_FINANCIALSTATEMENTHIERNODE
*  where FinancialStatementHierarchy = 'YBE'
*   AND ParentNode IN (   '08' , '012' )
*  into table @data(it_gross).
*
*

    SELECT
        fi~hierarchynodeval,
        ji~companycode,
        SUM( ji~amountincompanycodecurrency ) AS amnt
      FROM i_financialstatementhiernode AS fi
      LEFT OUTER JOIN i_journalentryitem AS ji
        ON ji~glaccount = fi~hierarchynodeval
      WHERE fi~financialstatementhierarchy = 'YBE'
       AND ji~ledger = '0L'
        AND fi~parentnode IN ( '08', '012' )

        AND ji~companycode = @io_companycode
        AND ji~postingdate BETWEEN @lv_first_day AND @lv_today
      GROUP BY
        fi~hierarchynodeval,
        ji~companycode

      INTO TABLE @DATA(it_gross).
    DATA:
      lt_gl_gross    TYPE TABLE OF i_journalentryitem-glaccount,
*  lt_gl_gross_t TYPE  i_journalentryitem-glaccount,
      lv_gross_total TYPE i_journalentryitem-amountincompanycodecurrency.


    LOOP AT it_gross INTO DATA(ls_gross).

      lv_gross_total = lv_gross_total + ls_gross-amnt.

    ENDLOOP.

    lv_gross_total = lv_gross_total * -1.
*    lv_gross_total = abs( lv_gross_total ).


    "cogs
*SELECT *
*FROM i_FINANCIALSTATEMENTHIERNODE
*WHERE FinancialStatementHierarchy = 'YBE'
*  AND ParentNode in ('011' , '09')
*INTO TABLE @DATA(it_47).
    SELECT
        fi~hierarchynodeval,
        ji~companycode,
        SUM( ji~amountincompanycodecurrency ) AS amnt
      FROM i_financialstatementhiernode AS fi
      LEFT OUTER JOIN i_journalentryitem AS ji
        ON ji~glaccount = fi~hierarchynodeval
      WHERE fi~financialstatementhierarchy = 'YBE'
       AND ji~ledger = '0L'
        AND fi~parentnode IN ('011' , '09')

        AND ji~companycode = @io_companycode
        AND ji~postingdate BETWEEN @lv_first_day AND @lv_today
      GROUP BY
        fi~hierarchynodeval,
        ji~companycode

      INTO TABLE @DATA(it_47).


    DATA:
      lt_gl_47    TYPE TABLE OF i_journalentryitem-glaccount,
*  lv_total_47 TYPE i_journalentryitem-AmountInCompanyCodeCurrency.
      lv_total_47 TYPE string.

    LOOP AT it_47 INTO DATA(ls_47).

      lv_total_47  = lv_total_47 + ls_47-amnt.

    ENDLOOP.

*DELETE ADJACENT DUPLICATES FROM lt_gl_47. "#EC CI_SORTED

*IF it_47 IS NOT INITIAL.
*
*  SELECT AmountInCompanyCodeCurrency
*  FROM I_JournalEntryItem
*  FOR ALL ENTRIES IN @lt_gl_47
*  WHERE CompanyCode = @io_companycode
*    AND Ledger      = '0L'
*    AND GLAccount   = @lt_gl_47-table_line
*    AND PostingDate BETWEEN @lv_first_day AND @lv_today
*  INTO TABLE @DATA(lt_journal_47).
*
*
*  lv_total_47 =
*    REDUCE i_journalentryitem-AmountInCompanyCodeCurrency(
*      INIT total = 0
*      FOR ls_amt IN lt_journal_47
*      NEXT total = total + ls_amt-AmountInCompanyCodeCurrency
*    ).
*
*ENDIF.

    lv_total_47 = abs(  lv_total_47 ).


    DATA lt_bill TYPE TABLE OF i_billingdocument-billingdocument.

    SELECT billingdocument
    FROM i_billingdocument
    WHERE companycode = @io_companycode
    AND billingdocumentdate BETWEEN @lv_first_day AND @lv_today
    INTO TABLE @lt_bill.

*SELECT
*conditionamount
*FROM I_BillingDocumentItemPrcgElmnt
*FOR ALL ENTRIES IN @lt_bill
*WHERE billingdocument = @lt_bill-table_line
*  AND conditiontype IN ( 'ZFRB', 'ZKF0' , 'ZFMS' )
*INTO TABLE @DATA(lt_freight).

    SELECT
    SUM( pr~conditionamount ) AS condmant
    FROM i_billingdocumentitemprcgelmnt AS pr
    LEFT OUTER JOIN i_billingdocument AS bg
    ON pr~billingdocument = bg~billingdocument
*    AND pr~ConditionType IN ( 'ZFRB', 'ZKF0' , 'ZFMS' )
     AND pr~conditiontype IN ( 'ZFRB' , 'ZFMS' )
     WHERE bg~billingdocumentdate BETWEEN @lv_first_day AND @lv_today
     AND bg~companycode = @io_companycode
     AND bg~distributionchannel IN ( '10' , '20' , '30' )
    INTO TABLE @DATA(lt_freight).

    DATA : lv_freight_total TYPE string.

    LOOP AT lt_freight INTO DATA(ls_frg).

      lv_freight_total = lv_freight_total + ls_frg-condmant.

    ENDLOOP.



    DATA : lv_46frg TYPE string.

    lv_46frg = |{ lv_total_47 } + { lv_freight_total  }|.

    DATA : lv_bel   TYPE p DECIMALS 2,
           lv_beal1 TYPE p DECIMALS 2.

    lv_freight_total = abs( lv_freight_total ).

    "Month wise
    IF lv_gross_total <> 0.

      lv_bel =
        ( ( lv_gross_total
            - lv_total_47
            - lv_freight_total )
          / lv_gross_total ) * 100.

      lv_bel = abs( lv_bel ).
      lv_total = abs( lv_total ).


*        lv_beal1 = ( lv_total / lv_bel ) * 100

      lv_beal1 = ( lv_without_freight / lv_bel ) * 100.
    ENDIF.

*DATA: lv_days TYPE i.
*lv_days = CONV i( lv_today+6(2) ).
*
*DATA : currmonthebit type string.
*
*currmonthebit = lv_beal1 / lv_days.




    DATA:
      lv_days             TYPE i,
      lv_total_days       TYPE i,
      currmonthebit       TYPE p DECIMALS 2,
      currmonthebit_total TYPE p DECIMALS 2.


    "Current passed days
    lv_days = CONV i( lv_today+6(2) ).


    "Get total days in current month
    CASE lv_today+4(2).

      WHEN '01' OR '03' OR '05' OR '07'
        OR '08' OR '10' OR '12'.
        lv_total_days = 31.

      WHEN '04' OR '06' OR '09' OR '11'.
        lv_total_days = 30.

      WHEN '02'.


        lv_year = CONV i( lv_today(4) ).

        IF ( lv_year MOD 4 = 0 AND lv_year MOD 100 <> 0 )
           OR ( lv_year MOD 400 = 0 ).
          lv_total_days = 29.
        ELSE.
          lv_total_days = 28.
        ENDIF.

    ENDCASE.


    "EBIT / current passed days
    currmonthebit = lv_beal1 / lv_total_days.


    "EBIT / total days of current month
    currmonthebit_total = lv_beal1 / lv_total_days.

    "Over all fiscal year.
    DATA: lv_fiscal_start TYPE sy-datum.
    lv_fiscal_start = |{ lv_today(4) }0401|.

    DATA: lv_a      TYPE p LENGTH 16 DECIMALS 2,
          lv_result TYPE p LENGTH 16 DECIMALS 2,
          lv_day    TYPE i.

    " Get the day-of-month from today's date (e.g. 26 if date is 20260526)
    lv_day = lv_today+6(2).

    " Step 1: a = ( lv_gross_total - lv_total_47 ) / lv_total_47 * 100
    IF lv_total_47 <> 0.
      lv_a = ( ( lv_gross_total - lv_total_47 ) / lv_gross_total ) * 100.

    ENDIF.

    " Step 2: result = ( ( lv_without_freight / a ) * 100 ) / lv_day
    IF lv_a <> 0 AND lv_day > 0.
      lv_result = ( ( lv_without_freight / lv_a ) * 100 ) / lv_total_days.
    ENDIF.



    DATA:
      lv_gross_total_fy   TYPE i_journalentryitem-amountincompanycodecurrency,
      lv_total_47_fy      TYPE i_journalentryitem-amountincompanycodecurrency,
      lv_freight_total_fy TYPE i_billingdocumentitemprcgelmnt-conditionamount,
      lv_bel_fy           TYPE p DECIMALS 2.


    IF it_gross IS NOT INITIAL.




*  SELECT AmountInCompanyCodeCurrency
*    FROM I_JournalEntryItem
*    FOR ALL ENTRIES IN @it_gross
*    WHERE CompanyCode = @io_companycode
*      AND Ledger      = '0L'
*      AND GLAccount   = @lt_gl_gross-table_line
*      AND PostingDate BETWEEN @lv_fiscal_start AND @lv_today
*    INTO TABLE @DATA(lt_journal_gross_fy).

      SELECT
         SUM( ji~amountincompanycodecurrency ) AS amount
       FROM i_financialstatementhiernode AS fi
       LEFT OUTER JOIN i_journalentryitem AS ji
         ON ji~glaccount = fi~hierarchynodeval
        WHERE ji~ledger = '0L'
          AND fi~financialstatementhierarchy = 'YBE'
         AND ji~companycode = @io_companycode
         AND ji~postingdate BETWEEN @lv_fiscal_start AND @lv_today
            AND fi~parentnode IN ( '08', '012' )

       GROUP BY
         fi~hierarchynodeval,
         ji~companycode
         INTO TABLE @DATA(lt_journal_gross_fy).
*
*  lv_gross_total_fy =
*    REDUCE i_journalentryitem-AmountInCompanyCodeCurrency(
*      INIT total_gross_fy = 0
*      FOR ls_gross_fy IN lt_journal_gross_fy
*      NEXT total_gross_fy =
*        total_gross_fy + ls_gross_fy-AmountInCompanyCodeCurrency
*    ).

    ENDIF.

    LOOP AT lt_journal_gross_fy INTO DATA(ls_fy).

      lv_gross_total_fy = lv_gross_total_fy + ls_fy-amount.

    ENDLOOP.

    lv_gross_total_fy = abs( lv_gross_total_fy ).


    "--------------------------------------------------------
    " 47 Total Fiscal Year
    "--------------------------------------------------------
    IF it_47 IS NOT INITIAL.

*  SELECT AmountInCompanyCodeCurrency
*    FROM I_JournalEntryItem
*    FOR ALL ENTRIES IN @lt_gl_47
*    WHERE CompanyCode = @io_companycode
*      AND Ledger      = '0L'
*      AND GLAccount   = @lt_gl_47-table_line
*      AND PostingDate BETWEEN @lv_fiscal_start AND @lv_today
*    INTO TABLE @DATA(lt_journal_47_fy).

      SELECT
          fi~hierarchynodeval,
          ji~companycode,
          SUM( ji~amountincompanycodecurrency ) AS amnt_47
        FROM i_financialstatementhiernode AS fi
        LEFT OUTER JOIN i_journalentryitem AS ji
          ON ji~glaccount = fi~hierarchynodeval

         WHERE ji~ledger = '0L'
           AND fi~financialstatementhierarchy = 'YBE'
             AND ji~companycode = @io_companycode
          AND ji~postingdate BETWEEN @lv_fiscal_start AND @lv_today
           AND fi~parentnode IN ('011' , '09')
        GROUP BY
          fi~hierarchynodeval,
          ji~companycode
          INTO TABLE @DATA(lt_journal_47_fy).


*  lv_total_47_fy =
*    REDUCE i_journalentryitem-AmountInCompanyCodeCurrency(
*      INIT total_47_fy = 0
*      FOR ls_47_fy IN lt_journal_47_fy
*      NEXT total_47_fy =
*        total_47_fy + ls_47_fy-AmountInCompanyCodeCurrency
*    ).

    ENDIF.

    LOOP AT lt_journal_47_fy INTO DATA(ls_47fy).

      lv_total_47_fy  = lv_total_47_fy + ls_47fy-amnt_47.

    ENDLOOP.

    lv_total_47_fy = abs( lv_total_47_fy ).


    "--------------------------------------------------------
    " Freight Fiscal Year
    "--------------------------------------------------------
*SELECT a~conditionamount
*  FROM I_BillingDocumentItemPrcgElmnt AS a
*  INNER JOIN I_BillingDocument AS b
*    ON a~BillingDocument = b~BillingDocument
*  WHERE b~CompanyCode = @io_companycode
*    AND b~BillingDocumentDate BETWEEN @lv_fiscal_start AND @lv_today
*    AND a~ConditionType IN ( 'ZFRB', 'ZKF0', 'ZFMS' )
*  INTO TABLE @DATA(lt_freight_fy).

*lv_freight_total_fy =
*  REDUCE i_billingdocumentitemprcgelmnt-conditionamount(
*    INIT total_freight_fy = 0
*    FOR ls_freight_fy IN lt_freight_fy
*    NEXT total_freight_fy =
*      total_freight_fy + ls_freight_fy-conditionamount
*  ).

    SELECT
    SUM( pr~conditionamount ) AS pramnt
    FROM i_billingdocumentitemprcgelmnt AS pr
    LEFT OUTER JOIN i_billingdocument AS bg
    ON pr~billingdocument = bg~billingdocument
    AND conditiontype IN ( 'ZFRB', 'ZKF0' , 'ZFMS' )
     WHERE bg~billingdocumentdate BETWEEN @lv_first_day AND @lv_today
      INTO TABLE @DATA(lt_freight_fy).


    LOOP AT lt_freight_fy INTO DATA(ls_frgyy).
      lv_freight_total_fy = lv_freight_total_fy + ls_frgyy-pramnt.
    ENDLOOP.

    lv_freight_total_fy = abs( lv_freight_total_fy ).

    "--------------------------------------------------------
    " Final Fiscal Year Percentage
    "--------------------------------------------------------
    IF lv_gross_total_fy <> 0.

      lv_bel_fy =
        (
          (
            lv_gross_total_fy
            - lv_total_47_fy
            - lv_freight_total_fy
          )
          / lv_gross_total_fy
        ) * 100.

      lv_bel_fy = abs( lv_bel_fy ).

    ENDIF.

    DATA lv_day_of_month TYPE i.
    DATA lv_curavg_day  TYPE p LENGTH 16 DECIMALS 2.

    " get today date
*lv_today = cl_abap_context_info=>get_system_date( ).

    " extract day (1–31)
    lv_day_of_month = lv_today+6(2).

    IF lv_day_of_month > 0.

      lv_curavg_day = lv_gross_total / lv_day_of_month.

    ENDIF.

    DATA:
      lv_5_percent  TYPE p LENGTH 16 DECIMALS 2,
      lv_10_percent TYPE p LENGTH 16 DECIMALS 2,
      lv_total_5    TYPE p LENGTH 16 DECIMALS 2,
      lv_total_10   TYPE p LENGTH 16 DECIMALS 2.


    lv_5_percent = lv_curavg_day * 5 / 100.

    " add 5%
    lv_total_5 = lv_curavg_day + lv_5_percent.



    " calculate 10%
    lv_10_percent = lv_curavg_day * 10 / 100.

    " add 10%
    lv_total_10 = lv_curavg_day + lv_10_percent.

    DATA:
      lv_next_month TYPE d,
      lv_days_month TYPE i.

*lv_today = cl_abap_context_info=>get_system_date( ).

    " first day of current month
    lv_first_day = lv_today.
    lv_first_day+6(2) = '01'.

    " first day of next month
    lv_next_month = lv_first_day.
    lv_next_month+4(2) = lv_next_month+4(2) + 1.

    IF lv_next_month+4(2) = '13'.
      lv_next_month(4) = lv_next_month(4) + 1.
      lv_next_month+4(2) = '01'.
    ENDIF.

    " subtract 1 day → last day current month
    lv_next_month = lv_next_month - 1.

    lv_days_month = lv_next_month+6(2).

    DATA:
      lv_gross_days TYPE p LENGTH 16 DECIMALS 2,
      lv_5_days     TYPE p LENGTH 16 DECIMALS 2,
      lv_10_days    TYPE p LENGTH 16 DECIMALS 2.

    lv_gross_days = lv_curavg_day * lv_days_month.

    lv_5_days     = lv_total_5 * lv_days_month.

    lv_10_days    = lv_total_10 * lv_days_month.

    DATA: lv_beal1_day  TYPE p LENGTH 16 DECIMALS 2.

    IF lv_days_month > 0.

      lv_beal1_day = lv_beal1 / lv_days_month.

    ENDIF.

    DATA:
      lv_mult_10        TYPE p LENGTH 16 DECIMALS 2,
      lv_sub_result     TYPE p LENGTH 16 DECIMALS 2,
      lv_remaining_days TYPE i,
      lv_final_value    TYPE p LENGTH 16 DECIMALS 2.


    " remaining days in current month
    lv_remaining_days = lv_days_month - lv_today+6(2).

    IF lv_remaining_days <= 0.
      lv_remaining_days = 1.
    ENDIF.


    " Step 1: multiply gross by 10
    lv_mult_10 = lv_gross_total * 10.


    " Step 2: subtract from lv_5_days
    lv_sub_result = lv_5_days - lv_gross_total.


    " Step 3: divide by remaining days
    lv_final_value = lv_sub_result / lv_remaining_days.

    DATA:
      lv_sub_result_beal1 TYPE p LENGTH 16 DECIMALS 2,
      lv_final_beal1      TYPE p LENGTH 16 DECIMALS 2,
      lv_sub_result_10    TYPE p LENGTH 16 DECIMALS 2,
      lv_final_value_10   TYPE p LENGTH 16 DECIMALS 2.


    " already calculated earlier
    " lv_mult_10 = lv_gross_total * 10.


    " for lv_10_days
    lv_sub_result_10 = lv_10_days - lv_gross_total.
    lv_final_value_10 = lv_sub_result_10 / lv_remaining_days.


    " for lv_beal1
    lv_sub_result_beal1 = abs( lv_beal1 - lv_gross_total ).
    lv_final_beal1      = lv_sub_result_beal1 / lv_remaining_days.


    DATA : currprofloss TYPE  p LENGTH 16 DECIMALS 2,
           sale1prof    TYPE  p LENGTH 16 DECIMALS 2,
           sale2prof    TYPE  p LENGTH 16 DECIMALS 2.


    currprofloss = abs( ( lv_gross_days * lv_bel ) / 100 ) - lv_without_freight.
    sale1prof = abs( ( lv_5_days * lv_bel ) / 100 ) - lv_without_freight.
    sale2prof = abs( ( lv_10_days * lv_bel ) / 100 ) - lv_without_freight.



    DATA:
      lv_first_last_month TYPE d,
      lv_last_last_month  TYPE d,
      lv_curr_first_day   TYPE d.

    " first day of current month
    lv_curr_first_day = lv_today.
    lv_curr_first_day+6(2) = '01'.

    " last day of last month
    lv_last_last_month = lv_curr_first_day - 1.

    " first day of last month
    lv_first_last_month = lv_last_last_month.
    lv_first_last_month+6(2) = '01'.

    DATA lv_curr_month_first TYPE d.

    " First day of current month
    lv_curr_month_first = lv_today.
    lv_curr_month_first+6(2) = '01'.

    DATA lv_previous_date TYPE d.

    lv_previous_date = lv_today - 1.

    DATA lv_gross_last_month TYPE i_journalentryitem-amountincompanycodecurrency.

    IF it_gross IS NOT INITIAL.

*  SELECT AmountInCompanyCodeCurrency
*  FROM I_JournalEntryItem
*  FOR ALL ENTRIES IN @lt_gl_gross
*  WHERE CompanyCode = @io_companycode
*    AND Ledger      = '0L'
*    AND GLAccount   = @lt_gl_gross-table_line
*    AND PostingDate BETWEEN @lv_curr_month_first AND @lv_previous_date
*  INTO TABLE @DATA(lt_journal_gross_lm).

      SELECT
         SUM( ji~amountincompanycodecurrency ) AS lm_amnt
       FROM i_financialstatementhiernode AS fi
       LEFT OUTER JOIN i_journalentryitem AS ji
         ON ji~glaccount = fi~hierarchynodeval
        WHERE ji~ledger = '0L'
          AND fi~financialstatementhierarchy = 'YBE'
         AND ji~companycode = @io_companycode
         AND ji~postingdate BETWEEN @lv_curr_month_first AND @lv_previous_date
            AND fi~parentnode IN ( '08', '012' )

       GROUP BY
         fi~hierarchynodeval,
         ji~companycode
       INTO TABLE @DATA(lt_journal_gross_lm).


*  lv_gross_last_month =
*    REDUCE i_journalentryitem-AmountInCompanyCodeCurrency(
*      INIT total = 0
*      FOR ls_gross_lm IN lt_journal_gross_lm
*      NEXT total = total + ls_gross_lm-AmountInCompanyCodeCurrency
*    ).

    ENDIF.

    LOOP AT lt_journal_gross_lm INTO DATA(ls_lmgross).

      lv_gross_last_month = lv_gross_last_month + ls_lmgross-lm_amnt.

    ENDLOOP.

    lv_gross_last_month = lv_gross_last_month * -1.

    DATA lv_gross_diff TYPE p LENGTH 16 DECIMALS 2.
*lv_gross_last_month = abs( lv_gross_last_month ).

    lv_gross_diff = lv_gross_total - lv_gross_last_month.

*lv_gross_diff = lv_gross_diff * -1.

    DATA:
      lv_calc_value TYPE p LENGTH 16 DECIMALS 2,
      lv_profit     TYPE p LENGTH 16 DECIMALS 2,
      lv_loss       TYPE p LENGTH 16 DECIMALS 2.


    " Step 1: calculate
    lv_calc_value =
          lv_gross_total
        - lv_total_47
        - lv_freight_total
        - lv_without_freight.


    " Step 2: assign value based on comparison
    IF lv_calc_value < 0.

      " profit value
      lv_loss = lv_calc_value.

    ELSE.

      " loss value
      lv_profit = lv_calc_value.

    ENDIF.
    "Previous month COGS (047)

    DATA lv_total_47_lm TYPE i_journalentryitem-amountincompanycodecurrency.

    IF it_47 IS NOT INITIAL.

*  SELECT AmountInCompanyCodeCurrency
*  FROM I_JournalEntryItem
*  FOR ALL ENTRIES IN @lt_gl_47
*  WHERE CompanyCode = @io_companycode
*    AND Ledger      = '0L'
*    AND GLAccount   = @lt_gl_47-table_line
*    AND PostingDate BETWEEN @lv_first_last_month AND @lv_last_last_month
*  INTO TABLE @DATA(lt_journal_47_lm).

      SELECT
          fi~hierarchynodeval,
          ji~companycode,
          SUM( ji~amountincompanycodecurrency ) AS amnt_47lm
        FROM i_financialstatementhiernode AS fi
        LEFT OUTER JOIN i_journalentryitem AS ji
          ON ji~glaccount = fi~hierarchynodeval

         WHERE ji~ledger = '0L'
           AND fi~financialstatementhierarchy = 'YBE'
             AND ji~companycode = @io_companycode
          AND ji~postingdate BETWEEN @lv_curr_month_first AND @lv_previous_date
           AND fi~parentnode IN ('011' , '09')
        GROUP BY
          fi~hierarchynodeval,
          ji~companycode
        INTO TABLE @DATA(lt_journal_47_lm).


*  lv_total_47_lm =
*    REDUCE i_journalentryitem-AmountInCompanyCodeCurrency(
*      INIT total = 0
*      FOR ls_47_lm IN lt_journal_47_lm
*      NEXT total = total + ls_47_lm-AmountInCompanyCodeCurrency
*    ).

    ENDIF.

    LOOP AT lt_journal_47_lm INTO DATA(ls_47lm).

      lv_total_47_lm  = lv_total_47_lm + ls_47lm-amnt_47lm.

    ENDLOOP.

    "Previous month AMNT1 value
    DATA lv_total_lm TYPE i_journalentryitem-amountincompanycodecurrency.

    IF it_47 IS NOT INITIAL.

      SELECT amountincompanycodecurrency
      FROM i_journalentryitem
      FOR ALL ENTRIES IN @lt_gl
      WHERE companycode = @io_companycode
        AND ledger      = '0L'
        AND glaccount   = @lt_gl-table_line
        AND postingdate BETWEEN @lv_curr_month_first AND @lv_previous_date
      INTO TABLE @DATA(lt_journal_lm).

      lv_total_lm =
        REDUCE i_journalentryitem-amountincompanycodecurrency(
          INIT total = 0
          FOR ls_lm IN lt_journal_lm
          NEXT total = total + ls_lm-amountincompanycodecurrency
        ).

    ENDIF.

    "Previous month Freight
    DATA lv_freight_total_lm TYPE i_billingdocumentitemprcgelmnt-conditionamount.

    DATA lt_bill_lm TYPE TABLE OF i_billingdocument-billingdocument.

*SELECT billingdocument
*FROM I_BillingDocument
*WHERE CompanyCode = @io_companycode
*INTO TABLE @lt_bill_lm.

    SELECT
    SUM( pr~conditionamount ) AS frg_lm
    FROM i_billingdocumentitemprcgelmnt AS pr
    LEFT OUTER JOIN i_billingdocument AS bg
    ON pr~billingdocument = bg~billingdocument
    AND conditiontype IN ( 'ZFRB', 'ZKF0' , 'ZFMS' )
     WHERE bg~billingdocumentdate BETWEEN @lv_first_day AND @lv_previous_date
    INTO TABLE @DATA(lt_freight_lm).

*lv_freight_total_lm =
*  REDUCE i_billingdocumentitemprcgelmnt-conditionamount(
*    INIT total = 0
*    FOR ls_f_lm IN lt_freight_lm
*    NEXT total = total + ls_f_lm-conditionamount
*  ).



    LOOP AT lt_freight_lm INTO DATA(ls_rglm).

      lv_freight_total_lm = lv_freight_total_lm + ls_rglm-frg_lm.

    ENDLOOP.

    DATA lv_bel_lm TYPE p LENGTH 16 DECIMALS 2.
    DATA lv_beal1_lm TYPE p LENGTH 16 DECIMALS 2.

    lv_bel_lm =
     ( ( lv_gross_last_month
         - lv_total_47_lm
         - lv_freight_total_lm )
       / lv_gross_last_month ) * 100.

    lv_beal1_lm = ( lv_total_lm / lv_bel_lm ) * 100.


    DATA:
      lv_calc_value_lm TYPE p LENGTH 16 DECIMALS 2,
      lv_prev_profit   TYPE p LENGTH 16 DECIMALS 2,
      lv_prev_loss     TYPE p LENGTH 16 DECIMALS 2.

    lv_calc_value_lm =
          lv_gross_last_month
        - lv_total_47_lm
        - lv_freight_total_lm
        - lv_without_freight.


    IF lv_calc_value_lm < 0.

      lv_prev_loss = lv_calc_value_lm.

    ELSE.

      lv_prev_profit = lv_calc_value_lm.

    ENDIF.

    DATA : lv_loss_diff TYPE p LENGTH 16 DECIMALS 2,
           lv_pro_diff  TYPE p LENGTH 16 DECIMALS 2.


    lv_loss_diff = lv_loss - lv_prev_loss.
    lv_pro_diff =  lv_profit - lv_prev_profit.


    SELECT hierarchynodeval
    FROM i_financialstatementhiernode
    WHERE financialstatementhierarchy = 'MPM'
      AND parentnode IN (   '036'  )
    INTO TABLE @DATA(it_36).

    DATA:
      lt_gl_36 TYPE TABLE OF i_journalentryitem-glaccount.

    LOOP AT it_36 INTO DATA(ls_36).


      DATA lv_gl_36 TYPE i_journalentryitem-glaccount.
      lv_gl_36 = ls_36-hierarchynodeval.

      " ALPHA conversion (leading zeros)
      lv_gl_36 = |{ lv_gl_36 ALPHA = IN }|.

      APPEND lv_gl_36 TO lt_gl_36.

    ENDLOOP.

*DELETE ADJACENT DUPLICATES FROM lt_gl_36.


    DATA lv_total_36 TYPE i_journalentryitem-amountincompanycodecurrency.

    IF lt_gl_36 IS NOT INITIAL.

      SELECT amountincompanycodecurrency
      FROM i_journalentryitem
      FOR ALL ENTRIES IN @lt_gl_36
      WHERE companycode = @io_companycode
        AND ledger      = '0L'
        AND glaccount   = @lt_gl_36-table_line
        AND postingdate  = @lv_today
      INTO TABLE @DATA(lt_journal_36).

      lv_total_36 =
        REDUCE i_journalentryitem-amountincompanycodecurrency(
          INIT total = 0
          FOR ls_36_amt IN lt_journal_36
          NEXT total = total + ls_36_amt-amountincompanycodecurrency
        ).

    ENDIF.

    lv_total_36 = abs( lv_total_36 ).


*    SELECT *                                  "#EC CI_ALL_FIELDS_NEEDED
*      FROM i_billingdocumentitemcube(
*            p_exchangeratetype = 'E' ,
*            p_displaycurrency = 'INR'   " example value
*          )
*      INTO TABLE @DATA(wa_rx).



*lv_today = cl_abap_context_info=>get_system_date( ).

    " first day of current month
    lv_first_day = lv_today.
    lv_first_day+6(2) = '01'.


*SELECT
*    b~billingquantityunit,
*    b~ProductGroup,
*    p~ProductGroupText,
*
*    SUM(
*        CASE
*            WHEN b~BillingDocumentDate = @lv_today
*            THEN b~BillingQuantity
*            ELSE 0
*        END
*    ) AS qty_today,
*
*    SUM(
*        CASE
*            WHEN b~BillingDocumentDate BETWEEN @lv_first_day AND @lv_today
*            THEN b~BillingQuantity
*            ELSE 0
*        END
*    ) AS qty_month,
*
*    SUM(
*        CASE
*            WHEN b~BillingDocumentDate BETWEEN @lv_first_day AND @lv_today
*            THEN b~NetAmountInDisplayCurrency
*            ELSE 0
*        END
*    ) AS net_month
*
*FROM I_BillingDocumentItemCube(
*        P_ExchangeRateType = 'M',
*        P_DisplayCurrency  = 'INR'
*     ) AS b
*
*LEFT JOIN I_ProductGroupText_2 AS p
*       ON p~ProductGroup = b~ProductGroup
*      AND p~Language = @sy-langu
*
*WHERE b~CompanyCode = @io_companycode
*
*GROUP BY
*    b~ProductGroup,
*    p~ProductGroupText,
*     b~billingquantityunit
*
*INTO TABLE @DATA(it_product_summary).

    "----------------------------------BY AT 03/06/2026 BEGIN-------------------------------

    "--------------------------------------------------------
    " Dynamic Customer Exclusion (Account Group ZSTO)
    "--------------------------------------------------------
    DATA lr_excluded_cust TYPE RANGE OF i_billingdocumentitemcube-soldtoparty.

    " 1. Find all customers that belong to the ZSTO account group
    SELECT customer
      FROM i_customer
      WHERE customeraccountgroup = 'ZSTO'
      INTO TABLE @DATA(lt_zsto_cust).

    " 2. Automatically build the NOT IN range table
    IF lt_zsto_cust IS NOT INITIAL.
      lr_excluded_cust = VALUE #( FOR ls_cust IN lt_zsto_cust
                                  ( sign = 'I' option = 'EQ' low = ls_cust-customer ) ).
    ENDIF.

    TYPES: BEGIN OF ty_raw,
             billingdocument          TYPE i_billingdocumentitemcube-billingdocument,
             billingquantityunit      TYPE i_billingdocumentitemcube-billingquantityunit,
             externalproductgroup     TYPE i_product-externalproductgroup,
             externalproductgroupname TYPE i_extprodgrptext-externalproductgroupname,

             qty_today                TYPE p LENGTH 16 DECIMALS 3,
             qty_month                TYPE p LENGTH 16 DECIMALS 3,
             net_month                TYPE p LENGTH 16 DECIMALS 2,

             cogm                     TYPE p LENGTH 15 DECIMALS 2,
             freight                  TYPE p LENGTH 15 DECIMALS 2,

             profit                   TYPE p LENGTH 15 DECIMALS 2,
             gpr                      TYPE p LENGTH 7  DECIMALS 2,

           END OF ty_raw.

    DATA: it_raw TYPE TABLE OF ty_raw.


    TYPES: BEGIN OF ty_summary,
             externalproductgroup     TYPE i_product-externalproductgroup,
             externalproductgroupname TYPE i_extprodgrptext-externalproductgroupname,
             billingquantityunit      TYPE i_billingdocumentitemcube-billingquantityunit,

             qty_today                TYPE p LENGTH 16 DECIMALS 3,
             qty_month                TYPE p LENGTH 16 DECIMALS 3,
             net_month                TYPE p LENGTH 16 DECIMALS 2,
             profit                   TYPE p LENGTH 16 DECIMALS 2,
             cogm                     TYPE p LENGTH 16 DECIMALS 2,
             freight                  TYPE p LENGTH 16 DECIMALS 2,
             gpr                      TYPE p LENGTH 7  DECIMALS 2,
              net_amnt_ysd24          TYPE p LENGTH 7  DECIMALS 2,
           END OF ty_summary.

    DATA: it_product_summary TYPE TABLE OF ty_summary.

    "-------------------------------
    " 2. DATE LOGIC

*lv_today = cl_abap_context_info=>get_system_date( ).
    lv_first_day = lv_today.
    lv_first_day+6(2) = '01'.

    "-------------------------------
    " 3. MAIN SELECT (WITH COGM + FREIGHT)
    "-------------------------------

    " Removed billingdocument from the type since we want total aggregation
    TYPES: BEGIN OF ty_cogm,
*             billingdocument      TYPE i_billingdocumentitemcube-billingdocument,
             externalproductgroup TYPE i_product-externalproductgroup,
             cogm                 TYPE p LENGTH 15 DECIMALS 2,
             freight              TYPE p LENGTH 15 DECIMALS 2,
           END OF ty_cogm.

    DATA: lt_cogm TYPE TABLE OF ty_cogm.

    SELECT
*        b~billingdocument,
        prod~externalproductgroup,
        SUM( z~cogm )    AS cogm,
        SUM( z~freight ) AS freight

    FROM zcogm AS z

    INNER JOIN i_billingdocumentitemcube(
            p_exchangeratetype = 'E',
            p_displaycurrency  = 'INR'
         ) AS b
      ON z~billingdocument = b~billingdocument

    INNER JOIN i_product AS prod
      ON prod~product = b~product

    WHERE b~companycode = @io_companycode
    AND b~soldtoparty NOT IN @lr_excluded_cust " <--- Dynamic ZSTO Exclusion
      AND prod~externalproductgroup NOT IN ( '2100', '2200', '5000', '5004' )

    GROUP BY
        prod~externalproductgroup
*        b~billingdocument

    INTO TABLE @lt_cogm.



*SELECT
*b~billingquantityunit,
*prod~externalproductgroup,
*ext_txt~externalproductgroupname,
*
*SUM(
*  CASE
*    WHEN b~billingdocumentdate = @lv_today
*    THEN b~billingquantity
*    ELSE 0
*  END ) AS qty_today,
*
*SUM(
*  CASE
*    WHEN b~billingdocumentdate BETWEEN @lv_first_day AND @lv_today
*    THEN b~billingquantity
*    ELSE 0
*  END ) AS qty_month,
*
*SUM(
*  CASE
*    WHEN b~billingdocumentdate BETWEEN @lv_first_day AND @lv_today
*    THEN b~netamountindisplaycurrency
*    ELSE 0
*  END ) AS net_month
*
*FROM i_billingdocumentitemcube(
*p_exchangeratetype = 'M',
*p_displaycurrency  = 'INR'
*) AS b
*
*LEFT JOIN i_product AS prod
*ON prod~product = b~product
*
*LEFT JOIN i_extprodgrptext AS ext_txt
*ON ext_txt~externalproductgroup = prod~externalproductgroup
*AND ext_txt~language = @sy-langu
*
*WHERE b~companycode = @io_companycode
*AND b~soldtoparty NOT IN @lr_excluded_cust
*AND prod~externalproductgroup NOT IN ( '2100', '2200', '5000', '5004' )
*
*GROUP BY
*b~billingquantityunit,
*prod~externalproductgroup,
*ext_txt~externalproductgroupname
*
*INTO CORRESPONDING FIELDS OF TABLE @it_product_summary.

*    SELECT
*        b~billingquantityunit,
*        prod~externalproductgroup,
*        ext_txt~externalproductgroupname,
*
*        SUM(
*          CASE
*            WHEN b~billingdocumentdate = @lv_today THEN
*              CASE
*                WHEN b~billingdocumenttype IN ( 'G2' , 'L2' )
*                  THEN 0
*                WHEN b~billingdocumenttype IN ( 'CBRE', 'S1', 'CR', 'RE' )
*                  THEN b~billingquantity * -1
*                ELSE b~billingquantity
*              END
*            ELSE 0
*          END ) AS qty_today,
*
*        SUM(
*          CASE
*            WHEN b~billingdocumentdate BETWEEN @lv_first_day AND @lv_today THEN
*              CASE
*                WHEN b~billingdocumenttype IN ( 'G2' , 'L2' )
*                  THEN 0
*                WHEN b~billingdocumenttype IN ( 'CBRE', 'S1', 'CR', 'RE' )
*                  THEN b~billingquantity * -1
*                ELSE b~billingquantity
*              END
*            ELSE 0
*          END ) AS qty_month,
*
*        SUM(
*          CASE
*            WHEN b~billingdocumentdate BETWEEN @lv_first_day AND @lv_today THEN
*              CASE
*                WHEN b~billingdocumenttype IN ( 'G2' , 'L2' )
*                  THEN 0
*                WHEN b~billingdocumenttype IN ( 'CBRE', 'S1', 'CR', 'RE' )
*                  THEN b~netamountindisplaycurrency * -1
*                ELSE b~netamountindisplaycurrency
*              END
*            ELSE 0
*          END ) AS net_month
*
*    FROM i_billingdocumentitemcube(
*           p_exchangeratetype = 'M',
*           p_displaycurrency  = 'INR'
*         ) AS b
*
*    LEFT JOIN i_product AS prod
*      ON prod~product = b~product
*
*    LEFT JOIN i_extprodgrptext AS ext_txt
*      ON ext_txt~externalproductgroup = prod~externalproductgroup
*     AND ext_txt~language = @sy-langu
*
*    WHERE b~companycode = @io_companycode
*      AND b~soldtoparty NOT IN @lr_excluded_cust
*      AND prod~externalproductgroup NOT IN ( '2100', '2200', '5000', '5004' )
*      AND b~distributionchannel  IN ( '10' , '20'  )
*
*    GROUP BY
*        b~billingquantityunit,
*        prod~externalproductgroup,
*        ext_txt~externalproductgroupname
*
*    INTO CORRESPONDING FIELDS OF TABLE @it_product_summary.


    SELECT
        b~billingquantityunit,
        prod~externalproductgroup,
        ext_txt~externalproductgroupname,

        SUM(
          CASE
            WHEN b~billingdocumentdate = @lv_today
              THEN
                   b~billingquantity
            ELSE 0
          END ) AS qty_today,

        SUM(
          CASE
            WHEN b~billingdocumentdate BETWEEN @lv_first_day AND @lv_today
                  THEN b~billingquantity
            ELSE 0
          END ) AS qty_month,

        SUM(
          CASE
            WHEN b~billingdocumentdate BETWEEN @lv_first_day AND @lv_today THEN
              b~amt_inr ELSE 0
              END )  AS net_month

    FROM zi_sales_reg_cube AS b

    LEFT JOIN i_product AS prod
      ON prod~product = b~material

    LEFT JOIN i_extprodgrptext AS ext_txt
      ON ext_txt~externalproductgroup = prod~externalproductgroup
     AND ext_txt~language = @sy-langu

    WHERE b~companycode = @io_companycode
      AND b~soldtoparty NOT IN @lr_excluded_cust
      AND prod~externalproductgroup NOT IN ( '2100', '2200', '5000', '5004' )
      AND b~distributionchannel  IN ( '10' , '20'  )

    GROUP BY
        b~billingquantityunit,
        prod~externalproductgroup,
        ext_txt~externalproductgroupname

    INTO CORRESPONDING FIELDS OF TABLE @it_product_summary.


    DATA lv_factor TYPE p LENGTH 5 DECIMALS 2 VALUE '0.80'.
    DATA lt_compressed LIKE it_product_summary.
    DATA ls_collect LIKE LINE OF it_product_summary.

    "collect
    LOOP AT it_product_summary ASSIGNING FIELD-SYMBOL(<fs>).
      IF io_companycode = '1000' AND <fs>-billingquantityunit = 'KG'.
        <fs>-qty_today            = <fs>-qty_today / 1000.
        <fs>-qty_month            = <fs>-qty_month / 1000.
        <fs>-billingquantityunit = 'MT'.
      ELSEIF io_companycode = '2000' AND <fs>-billingquantityunit = 'L'.
        <fs>-qty_today            = <fs>-qty_today * lv_factor.
        <fs>-qty_month            = <fs>-qty_month * lv_factor.
        <fs>-billingquantityunit = 'KG'.
      ENDIF.

      CLEAR ls_collect.
      ls_collect = CORRESPONDING #( <fs> ).
      COLLECT ls_collect INTO lt_compressed.

    ENDLOOP.

    it_product_summary = lt_compressed.

    TYPES: BEGIN OF ty_profitz,
             externalproductgroup TYPE i_product-externalproductgroup,
             profitvalue          TYPE p LENGTH 16 DECIMALS 2,
             netvalue           TYPE p LENGTH 16 DECIMALS 2,
           END OF ty_profitz.

    DATA: lt_profitz TYPE TABLE OF ty_profitz,
          ls_profitz TYPE ty_profitz.

    SELECT
        externalproductgroup,
sum( AssessableValue ) as netvalue,
        SUM( totalprofitvalue ) AS profitvalue
    FROM z_ysd24_n
    WHERE salesorganization = @io_companycode
      AND customernumber NOT IN @lr_excluded_cust
      AND externalproductgroup NOT IN ( '2100', '2200', '5000', '5004' )
      AND distributionchannel IN ( '10', '20' )
      AND billingdocumenttype NOT IN ( 'L2', 'G2' )
      AND invoicedate BETWEEN @lv_first_day AND @lv_today
    GROUP BY externalproductgroup
    INTO CORRESPONDING FIELDS OF TABLE @lt_profitz.


    DATA(lv_cogm)     = 0.
    DATA(lv_freight)  = 0.


    LOOP AT it_product_summary INTO DATA(ls_sum).

      READ TABLE lt_cogm INTO DATA(ls_cogm)
           WITH KEY externalproductgroup = ls_sum-externalproductgroup.

      IF sy-subrc = 0.
        ls_sum-cogm    = ls_cogm-cogm.
        ls_sum-freight = ls_cogm-freight.
      ENDIF.

      ls_sum-profit =
          ls_sum-net_month
        - ls_sum-cogm
        - ls_sum-freight.

      IF ls_sum-net_month <> 0.
        ls_sum-gpr =
*          ( ls_sum-profit * 100 ) / ls_sum-net_month.
             ( ls_sum-profit / ls_sum-net_month ) * 100 .
      ENDIF.

      MODIFY it_product_summary FROM ls_sum.

    ENDLOOP.

    "YSD24

    LOOP AT it_product_summary INTO DATA(ls_sumz).

      READ TABLE lt_profitz INTO DATA(ls_profitm)
           WITH KEY externalproductgroup = ls_sumz-externalproductgroup.

      IF sy-subrc = 0.
        ls_sumz-profit = ls_profitm-profitvalue.
        ls_sumz-net_amnt_ysd24   = ls_profitm-netvalue.
      ENDIF.

      IF ls_sumz-net_amnt_ysd24 <> 0.
        ls_sumz-gpr =
          ( ls_sumz-profit / ls_sumz-net_amnt_ysd24 ) * 100.
      ENDIF.

      MODIFY it_product_summary FROM ls_sumz.

    ENDLOOP.

*lv_today = cl_abap_context_info=>get_system_date( ).
    " first day of current month


    lv_first_day = lv_today.
    lv_first_day+6(2) = '01'.


    DATA: it_export_raw TYPE TABLE OF ty_raw.

*    SELECT
*        b~billingdocument,
*        b~billingquantityunit,
*        prod~externalproductgroup,
*        ext_txt~externalproductgroupname,
*
*        SUM(
*            CASE
*                WHEN b~billingdocumentdate = @lv_today
*                THEN b~billingquantity
*                ELSE 0
*            END
*        ) AS qty_today,
*
*        SUM(
*            CASE
*                WHEN b~billingdocumentdate BETWEEN @lv_first_day AND @lv_today
*                THEN b~billingquantity
*                ELSE 0
*            END
*        ) AS qty_month,
*
*        SUM(
*            CASE
*                WHEN b~billingdocumentdate BETWEEN @lv_first_day AND @lv_today
*                THEN b~netamountindisplaycurrency
*                ELSE 0
*            END
*        ) AS net_month
*
*    FROM i_billingdocumentitemcube(
*            p_exchangeratetype = 'M',
*            p_displaycurrency  = 'INR'
*         ) AS b
*
*    " 1. Join to Product to get External Product Group
*    LEFT JOIN i_product AS prod
*      ON prod~product = b~product
*
*    " 2. Join to get the Text
*    LEFT JOIN i_extprodgrptext AS ext_txt
*      ON ext_txt~externalproductgroup = prod~externalproductgroup
*      AND ext_txt~language            = @sy-langu
*
*    WHERE b~companycode = @io_companycode
*      AND b~distributionchannel = '30'
*
*    GROUP BY
*        b~billingdocument,
*        prod~externalproductgroup,
*        ext_txt~externalproductgroupname,
*        b~billingquantityunit
*
**    INTO TABLE @it_export_raw.
*INTO CORRESPONDING FIELDS OF TABLE @it_export_raw.


    "Main
*    SELECT
*        b~billingdocument,
*        b~billingquantityunit,
*        prod~externalproductgroup,
*        ext_txt~externalproductgroupname,
*
*        SUM(
*            CASE
*                WHEN b~billingdocumentdate = @lv_today
*                THEN
*                    CASE
*                        WHEN b~billingdocumenttype IN ( 'G2' , 'L2' )
*                            THEN 0
*                        WHEN b~billingdocumenttype IN ( 'CBRE', 'S1', 'CR', 'RE' )
*                            THEN b~billingquantity * -1
*                        ELSE b~billingquantity
*                    END
*                ELSE 0
*            END
*        ) AS qty_today,
*
*        SUM(
*            CASE
*                WHEN b~billingdocumentdate BETWEEN @lv_first_day AND @lv_today
*                THEN
*                    CASE
*                        WHEN b~billingdocumenttype IN ( 'G2' , 'L2' )
*                            THEN 0
*                        WHEN b~billingdocumenttype IN ( 'CBRE', 'S1', 'CR', 'RE' )
*                            THEN b~billingquantity * -1
*                        ELSE b~billingquantity
*                    END
*                ELSE 0
*            END
*        ) AS qty_month,
*
*        SUM(
*            CASE
*                WHEN b~billingdocumentdate BETWEEN @lv_first_day AND @lv_today
*                THEN
*                    CASE
*                        WHEN b~billingdocumenttype IN ( 'G2' , 'L2' )
*                            THEN 0
*                        WHEN b~billingdocumenttype IN ( 'CBRE', 'S1', 'CR', 'RE' )
*                            THEN b~netamountindisplaycurrency * -1
*                        ELSE b~netamountindisplaycurrency
*                    END
*                ELSE 0
*            END
*        ) AS net_month
*
*    FROM i_billingdocumentitemcube(
*            p_exchangeratetype = 'M',
*            p_displaycurrency  = 'INR'
*         ) AS b
*
*    LEFT JOIN i_product AS prod
*      ON prod~product = b~product
*
*    LEFT JOIN i_extprodgrptext AS ext_txt
*      ON ext_txt~externalproductgroup = prod~externalproductgroup
*     AND ext_txt~language            = @sy-langu
*
*    WHERE b~companycode = @io_companycode
*      AND b~distributionchannel  IN ( '30' )
*
*    GROUP BY
*        b~billingdocument,
*        prod~externalproductgroup,
*        ext_txt~externalproductgroupname,
*        b~billingquantityunit
*
*    INTO CORRESPONDING FIELDS OF TABLE @it_export_raw.

    SELECT
      b~billingdocument,
      b~billingquantityunit,
      prod~externalproductgroup,
      ext_txt~externalproductgroupname,

      SUM(
        CASE
          WHEN b~billingdocumentdate = @lv_today THEN b~billingquantity
          ELSE 0
        END ) AS qty_today,

      SUM(
        CASE
          WHEN b~billingdocumentdate BETWEEN @lv_first_day AND @lv_today THEN b~billingquantity
          ELSE 0
        END ) AS qty_month,

      SUM(
        CASE
          WHEN b~billingdocumentdate BETWEEN @lv_first_day AND @lv_today
          THEN b~amt_inr
          ELSE 0
        END ) AS net_month

   FROM zi_sales_reg_cube AS b

  LEFT JOIN i_product AS prod
    ON prod~product = b~material

  LEFT JOIN i_extprodgrptext AS ext_txt
    ON ext_txt~externalproductgroup = prod~externalproductgroup
   AND ext_txt~language            = @sy-langu

  WHERE b~companycode = @io_companycode
    AND b~distributionchannel IN ( '30' )

  GROUP BY
      b~billingdocument,
      prod~externalproductgroup,
      ext_txt~externalproductgroupname,
      b~billingquantityunit

  INTO CORRESPONDING FIELDS OF TABLE @it_export_raw.




    DATA lv_factor_exp TYPE p LENGTH 5 DECIMALS 2 VALUE '0.80'.

    DATA lt_compressed_exp LIKE it_export_raw.
    DATA ls_collect_exp LIKE LINE OF it_export_raw.


    LOOP AT it_export_raw ASSIGNING FIELD-SYMBOL(<fs_exp>).

      IF io_companycode = '1000'
      AND <fs_exp>-billingquantityunit = 'KG'.

        <fs_exp>-qty_today            = <fs_exp>-qty_today / 1000.
        <fs_exp>-qty_month            = <fs_exp>-qty_month / 1000.
        <fs_exp>-billingquantityunit  = 'MT'.

      ELSEIF io_companycode = '2000'
      AND <fs_exp>-billingquantityunit = 'L'.

        <fs_exp>-qty_today            = <fs_exp>-qty_today * lv_factor_exp.
        <fs_exp>-qty_month            = <fs_exp>-qty_month * lv_factor_exp.
        <fs_exp>-billingquantityunit  = 'KG'.

      ENDIF.

      CLEAR ls_collect_exp.
      ls_collect_exp = CORRESPONDING #( <fs_exp> ).
      COLLECT ls_collect_exp INTO lt_compressed_exp.
    ENDLOOP.

    it_export_raw = lt_compressed_exp.

    TYPES: BEGIN OF ty_profitz_exp,
             externalproductgroup TYPE i_product-externalproductgroup,
             profitvalue          TYPE p LENGTH 16 DECIMALS 2,
               netvalue           TYPE p LENGTH 16 DECIMALS 2,
           END OF ty_profitz_exp.

    DATA: lt_profitz_exp TYPE TABLE OF ty_profitz_exp,
          ls_profitz_exp TYPE ty_profitz_exp.

    SELECT
  externalproductgroup,
  SUM( totalprofitvalue ) AS profitvalue,
  sum( AssessableValue ) as netvalue
FROM z_ysd24_n
WHERE salesorganization    = @io_companycode
      AND customernumber NOT IN @lr_excluded_cust
 AND externalproductgroup NOT IN ( '2100', '2200', '5000', '5004' )
AND distributionchannel  IN ( '30' )
   AND billingdocumenttype NOT IN ( 'L2', 'G2' )
AND invoicedate BETWEEN @lv_first_day AND @lv_today
GROUP BY externalproductgroup
  INTO CORRESPONDING FIELDS OF TABLE @lt_profitz_exp.





    " --- Aggregate to Summary Level First ---
    DATA: it_export TYPE TABLE OF ty_summary.

    SELECT
        r~externalproductgroup,
        r~externalproductgroupname,
        r~billingquantityunit,

        SUM( r~qty_today ) AS qty_today,
        SUM( r~qty_month ) AS qty_month,
        SUM( r~net_month ) AS net_month

    FROM @it_export_raw AS r
    GROUP BY
        r~externalproductgroup,
        r~externalproductgroupname,
        r~billingquantityunit
    INTO CORRESPONDING FIELDS OF TABLE @it_export.

    " --- Calculate Profit at the Summary Level ---
    CLEAR: ls_cogm.

*    LOOP AT it_export INTO DATA(ls_sumd).
*
*      READ TABLE lt_cogm INTO ls_cogm
*           WITH KEY externalproductgroup = ls_sumd-externalproductgroup.
*
*      IF sy-subrc = 0.
*        ls_sumd-cogm    = ls_cogm-cogm.
*        ls_sumd-freight = ls_cogm-freight.
*      ELSE.
*        CLEAR: ls_sumd-cogm, ls_sumd-freight.
*      ENDIF.
*
*      ls_sumd-profit = ls_sumd-net_month - ls_sumd-cogm - ls_sumd-freight.
*
*      IF ls_sumd-net_month <> 0.
*        ls_sumd-gpr = ( ls_sumd-profit * 100 ) / ls_sumd-net_month.
*      ENDIF.
*
*      MODIFY it_export FROM ls_sumd.
*    ENDLOOP.
*



    LOOP AT it_export INTO DATA(ls_sumd_z).

      READ TABLE lt_profitz_exp INTO DATA(ls_profitm_exp)
           WITH KEY externalproductgroup = ls_sumd_z-externalproductgroup.

      IF sy-subrc = 0.
        ls_sumd_z-profit = ls_profitm_exp-profitvalue.
        ls_sumd_z-net_amnt_ysd24  = ls_profitm_exp-netvalue.
      ENDIF.

      IF ls_sumd_z-net_amnt_ysd24 <> 0.
        ls_sumd_z-gpr =
          ( ls_sumd_z-profit / ls_sumd_z-net_amnt_ysd24 ) * 100.
      ENDIF.

      MODIFY it_export FROM ls_sumd_z.

    ENDLOOP.

    DATA: it_holca_raw TYPE TABLE OF ty_raw.

*    SELECT
*        b~billingdocument,
*        b~billingquantityunit,
*        prod~externalproductgroup,
*        ext_txt~externalproductgroupname,
*
*        SUM( CASE WHEN b~billingdocumentdate = @lv_today
*                  THEN b~billingquantity ELSE 0 END ) AS qty_today,
*
*        SUM( CASE WHEN b~billingdocumentdate BETWEEN @lv_first_day AND @lv_today
*                  THEN b~billingquantity ELSE 0 END ) AS qty_month,
*
*        SUM( CASE WHEN b~billingdocumentdate BETWEEN @lv_first_day AND @lv_today
*                  THEN b~netamountindisplaycurrency ELSE 0 END ) AS net_month
*
*    FROM i_billingdocumentitemcube(
*            p_exchangeratetype = 'M',
*            p_displaycurrency  = 'INR'
*         ) AS b
*
*    LEFT JOIN i_product AS prod
*      ON prod~product = b~product
*
*    LEFT JOIN i_extprodgrptext AS ext_txt
*      ON ext_txt~externalproductgroup = prod~externalproductgroup
*      AND ext_txt~language            = @sy-langu
*
*    WHERE b~companycode = @io_companycode
*      AND prod~externalproductgroup = '1400' " <--- Updated filter field
*      AND b~plant NOT IN ( '1006', '1008', '1200', '1201' )
*      AND b~soldtoparty NOT IN @lr_excluded_cust " <--- Dynamic ZSTO Exclusion
*      AND prod~externalproductgroup NOT IN ( '2100', '2200', '5000', '5004' )
*
*    GROUP BY
*        b~billingdocument,
*        prod~externalproductgroup,
*        ext_txt~externalproductgroupname,
*        b~billingquantityunit
*
*    INTO TABLE @it_holca_raw.
    "main
*    SELECT
*        b~billingdocument,
*        b~billingquantityunit,
*        prod~externalproductgroup,
*        ext_txt~externalproductgroupname,
*
*        SUM(
*          CASE
*            WHEN b~billingdocumentdate = @lv_today
*            THEN
*              CASE
*                WHEN b~billingdocumenttype IN ( 'G2' , 'L2' )
*                  THEN 0
*                WHEN b~billingdocumenttype IN ( 'CBRE', 'S1', 'CR', 'RE' )
*                  THEN b~billingquantity * -1
*                ELSE b~billingquantity
*              END
*            ELSE 0
*          END
*        ) AS qty_today,
*
*        SUM(
*          CASE
*            WHEN b~billingdocumentdate BETWEEN @lv_first_day AND @lv_today
*            THEN
*              CASE
*                WHEN b~billingdocumenttype IN ( 'G2' , 'L2' )
*                  THEN 0
*                WHEN b~billingdocumenttype IN ( 'CBRE', 'S1', 'CR', 'RE' )
*                  THEN b~billingquantity * -1
*                ELSE b~billingquantity
*              END
*            ELSE 0
*          END
*        ) AS qty_month,
*
*        SUM(
*          CASE
*            WHEN b~billingdocumentdate BETWEEN @lv_first_day AND @lv_today
*            THEN
*              CASE
*                WHEN b~billingdocumenttype IN ( 'G2' , 'L2' )
*                  THEN 0
*                WHEN b~billingdocumenttype IN ( 'CBRE', 'S1', 'CR', 'RE' )
*                  THEN b~netamountindisplaycurrency * -1
*                ELSE b~netamountindisplaycurrency
*              END
*            ELSE 0
*          END
*        ) AS net_month
*
*    FROM i_billingdocumentitemcube(
*            p_exchangeratetype = 'M',
*            p_displaycurrency  = 'INR'
*         ) AS b
*
*    LEFT JOIN i_product AS prod
*      ON prod~product = b~product
*
*    LEFT JOIN i_extprodgrptext AS ext_txt
*      ON ext_txt~externalproductgroup = prod~externalproductgroup
*     AND ext_txt~language            = @sy-langu
*
*    WHERE b~companycode = @io_companycode
*      AND prod~externalproductgroup = '1400'
*      AND b~plant NOT IN ( '1006', '1008', '1200', '1201' )
*      AND b~soldtoparty NOT IN @lr_excluded_cust
*      AND prod~externalproductgroup NOT IN ( '2100', '2200', '5000', '5004' )
*      AND b~distributionchannel  IN ( '10' , '20'  )
*    GROUP BY
*        b~billingdocument,
*        prod~externalproductgroup,
*        ext_txt~externalproductgroupname,
*        b~billingquantityunit
*
*    INTO TABLE @it_holca_raw.

    SELECT
        b~billingdocument,
        b~billingquantityunit,
        prod~externalproductgroup,
        ext_txt~externalproductgroupname,

        SUM(
          CASE
            WHEN b~billingdocumentdate = @lv_today THEN b~billingquantity
            ELSE 0
          END ) AS qty_today,

        SUM(
          CASE
            WHEN b~billingdocumentdate BETWEEN @lv_first_day AND @lv_today THEN b~billingquantity
            ELSE 0
          END ) AS qty_month,

        SUM(
          CASE
            WHEN b~billingdocumentdate BETWEEN @lv_first_day AND @lv_today
            THEN b~amt_inr
            ELSE 0
          END ) AS net_month

     FROM zi_sales_reg_cube AS b

    LEFT JOIN i_product AS prod
      ON prod~product = b~material

    LEFT JOIN i_extprodgrptext AS ext_txt
      ON ext_txt~externalproductgroup = prod~externalproductgroup
     AND ext_txt~language            = @sy-langu

    WHERE b~companycode = @io_companycode
      AND prod~externalproductgroup = '1400'
      AND b~plant NOT IN ( '1006', '1008', '1200', '1201' )
      AND b~soldtoparty NOT IN @lr_excluded_cust
      AND prod~externalproductgroup NOT IN ( '2100', '2200', '5000', '5004' )
      AND b~distributionchannel IN ( '10' , '20'  )

    GROUP BY
        b~billingdocument,
        prod~externalproductgroup,
        ext_txt~externalproductgroupname,
        b~billingquantityunit

    INTO TABLE @it_holca_raw.


    DATA lv_factor_holca TYPE p LENGTH 5 DECIMALS 2 VALUE '0.80'.
    DATA lt_compressed_hol LIKE it_holca_raw.
    DATA ls_collect_hol LIKE LINE OF it_holca_raw.

    DATA: lt_profitz_holca TYPE TABLE OF ty_profitz,
          ls_profitz_holca TYPE ty_profitz.

    SELECT
  externalproductgroup,
  SUM( totalprofitvalue ) AS profitvalue,
  sum( AssessableValue ) as netvalue
FROM z_ysd24_n
WHERE salesorganization   = @io_companycode
AND externalproductgroup = '1400'
AND customernumber NOT IN @lr_excluded_cust
AND distributionchannel  IN ( '10', '20' )
  AND billingdocumenttype NOT IN ( 'L2', 'G2' )
   AND plant NOT IN ( '1006', '1008', '1200', '1201' )
AND invoicedate BETWEEN @lv_first_day AND @lv_today
GROUP BY externalproductgroup
  INTO CORRESPONDING FIELDS OF TABLE @lt_profitz_holca.




    LOOP AT it_holca_raw ASSIGNING FIELD-SYMBOL(<fs_holca>).

      IF io_companycode = '1000'
      AND <fs_holca>-billingquantityunit = 'KG'.

        <fs_holca>-qty_today            = <fs_holca>-qty_today / 1000.
        <fs_holca>-qty_month            = <fs_holca>-qty_month / 1000.
        <fs_holca>-billingquantityunit  = 'MT'.

      ELSEIF io_companycode = '2000'
      AND <fs_holca>-billingquantityunit = 'L'.

        <fs_holca>-qty_today            = <fs_holca>-qty_today * lv_factor_holca.
        <fs_holca>-qty_month            = <fs_holca>-qty_month * lv_factor_holca.
        <fs_holca>-billingquantityunit  = 'KG'.

      ENDIF.

      CLEAR ls_collect_hol.
      ls_collect_hol = CORRESPONDING #( <fs_holca> ).
      COLLECT ls_collect_hol INTO lt_compressed_hol.

    ENDLOOP.

    it_holca_raw = lt_compressed_hol.

    " --- Aggregate to Summary Level First ---
    DATA: it_holca TYPE TABLE OF ty_summary.

    SELECT
        r~externalproductgroup,
        r~externalproductgroupname,
        r~billingquantityunit,
        SUM( r~qty_today ) AS qty_today,
        SUM( r~qty_month ) AS qty_month,
        SUM( r~net_month ) AS net_month
    FROM @it_holca_raw AS r
    GROUP BY
        r~externalproductgroup,
        r~externalproductgroupname,
        r~billingquantityunit
    INTO TABLE @it_holca.

*    " --- Calculate Profit at the Summary Level ---
*    LOOP AT it_holca INTO DATA(ls_holca_sum).
*
*      READ TABLE lt_cogm INTO ls_cogm
*           WITH KEY externalproductgroup = ls_holca_sum-externalproductgroup.
*
*      IF sy-subrc = 0.
*        lv_cogm    = ls_cogm-cogm.
*        lv_freight = ls_cogm-freight.
*      ELSE.
*        lv_cogm    = 0.
*        lv_freight = 0.
*      ENDIF.
*
*      ls_holca_sum-profit = ls_holca_sum-net_month - lv_cogm - lv_freight.
*
*      IF ls_holca_sum-net_month <> 0.
*        ls_holca_sum-gpr = ( ls_holca_sum-profit * 100 ) / ls_holca_sum-net_month.
*      ENDIF.
*
*      MODIFY it_holca FROM ls_holca_sum.
*    ENDLOOP.

    LOOP AT it_holca INTO DATA(ls_holca_z).

      READ TABLE lt_profitz_holca INTO DATA(ls_profitm_holca)
           WITH KEY externalproductgroup = ls_holca_z-externalproductgroup.

      IF sy-subrc = 0.
        ls_holca_z-profit = ls_profitm_holca-profitvalue.
        ls_holca_z-net_amnt_ysd24 = ls_profitm_holca-netvalue.
      ENDIF.

      IF ls_holca_z-net_amnt_ysd24 <> 0.
        ls_holca_z-gpr =
          ( ls_holca_z-profit / ls_holca_z-net_amnt_ysd24 ) * 100.
      ENDIF.

      MODIFY it_holca FROM ls_holca_z.

    ENDLOOP.


    DATA: it_cheeyar_raw TYPE TABLE OF ty_raw.

*    SELECT
*        b~billingdocument,
*        b~billingquantityunit,
*        prod~externalproductgroup,
*        ext_txt~externalproductgroupname,
*
*        SUM( CASE WHEN b~billingdocumentdate = @lv_today
*                  THEN b~billingquantity ELSE 0 END ) AS qty_today,
*
*        SUM( CASE WHEN b~billingdocumentdate BETWEEN @lv_first_day AND @lv_today
*                  THEN b~billingquantity ELSE 0 END ) AS qty_month,
*
*        SUM( CASE WHEN b~billingdocumentdate BETWEEN @lv_first_day AND @lv_today
*                  THEN b~netamountindisplaycurrency ELSE 0 END ) AS net_month
*
*    FROM i_billingdocumentitemcube(
*            p_exchangeratetype = 'M',
*            p_displaycurrency  = 'INR'
*         ) AS b
*
*    LEFT JOIN i_product AS prod
*      ON prod~product = b~product
*
*    LEFT JOIN i_extprodgrptext AS ext_txt
*      ON ext_txt~externalproductgroup = prod~externalproductgroup
*      AND ext_txt~language            = @sy-langu
*
*    WHERE b~companycode = '1000'
*      AND b~plant IN ( '1006','1008' )
*      AND prod~externalproductgroup = '1400'
*      AND b~soldtoparty NOT IN @lr_excluded_cust " <--- Dynamic ZSTO Exclusion
*      AND prod~externalproductgroup NOT IN ( '2100', '2200', '5000', '5004' )
*
*    GROUP BY
*        b~billingdocument,
*        prod~externalproductgroup,
*        ext_txt~externalproductgroupname,
*        b~billingquantityunit
*
*    INTO TABLE @it_cheeyar_raw.


*    SELECT
*        b~billingdocument,
*        b~billingquantityunit,
*        prod~externalproductgroup,
*        ext_txt~externalproductgroupname,
*
*        SUM(
*          CASE
*            WHEN b~billingdocumentdate = @lv_today
*            THEN
*              CASE
*                WHEN b~billingdocumenttype IN ( 'G2' , 'L2' )
*                  THEN 0
*                WHEN b~billingdocumenttype IN ( 'CBRE', 'S1', 'CR', 'RE' )
*                  THEN b~billingquantity * -1
*                ELSE b~billingquantity
*              END
*            ELSE 0
*          END
*        ) AS qty_today,
*
*        SUM(
*          CASE
*            WHEN b~billingdocumentdate BETWEEN @lv_first_day AND @lv_today
*            THEN
*              CASE
*                WHEN b~billingdocumenttype IN ( 'G2' , 'L2' )
*                  THEN 0
*                WHEN b~billingdocumenttype IN ( 'CBRE', 'S1', 'CR', 'RE' )
*                  THEN b~billingquantity * -1
*                ELSE b~billingquantity
*              END
*            ELSE 0
*          END
*        ) AS qty_month,
*
*        SUM(
*          CASE
*            WHEN b~billingdocumentdate BETWEEN @lv_first_day AND @lv_today
*            THEN
*              CASE
*                WHEN b~billingdocumenttype IN ( 'G2' , 'L2' )
*                  THEN 0
*                WHEN b~billingdocumenttype IN ( 'CBRE', 'S1', 'CR', 'RE' )
*                  THEN b~netamountindisplaycurrency * -1
*                ELSE b~netamountindisplaycurrency
*              END
*            ELSE 0
*          END
*        ) AS net_month
*
*    FROM i_billingdocumentitemcube(
*            p_exchangeratetype = 'M',
*            p_displaycurrency  = 'INR'
*         ) AS b
*
*    LEFT JOIN i_product AS prod
*      ON prod~product = b~product
*
*    LEFT JOIN i_extprodgrptext AS ext_txt
*      ON ext_txt~externalproductgroup = prod~externalproductgroup
*     AND ext_txt~language            = @sy-langu
*
*    WHERE b~companycode = '1000'
*      AND b~plant IN ( '1006', '1008' )
*      AND prod~externalproductgroup = '1400'
*      AND b~soldtoparty NOT IN @lr_excluded_cust
*      AND prod~externalproductgroup NOT IN ( '2100', '2200', '5000', '5004' )
*      AND b~distributionchannel  IN ( '10' , '20'  )
*    GROUP BY
*        b~billingdocument,
*        prod~externalproductgroup,
*        ext_txt~externalproductgroupname,
*        b~billingquantityunit
*
*    INTO TABLE @it_cheeyar_raw.



    SELECT
        b~billingdocument,
        b~billingquantityunit,
        prod~externalproductgroup,
        ext_txt~externalproductgroupname,

        SUM(
          CASE
            WHEN b~billingdocumentdate = @lv_today THEN b~billingquantity
            ELSE 0
          END ) AS qty_today,

        SUM(
          CASE
            WHEN b~billingdocumentdate BETWEEN @lv_first_day AND @lv_today THEN b~billingquantity
            ELSE 0
          END ) AS qty_month,

        SUM(
          CASE
            WHEN b~billingdocumentdate BETWEEN @lv_first_day AND @lv_today
            THEN b~amt_inr
            ELSE 0
          END ) AS net_month

     FROM zi_sales_reg_cube AS b

    LEFT JOIN i_product AS prod
      ON prod~product = b~material

    LEFT JOIN i_extprodgrptext AS ext_txt
      ON ext_txt~externalproductgroup = prod~externalproductgroup
     AND ext_txt~language            = @sy-langu

    WHERE b~companycode = '1000'
      AND b~plant IN ( '1006', '1008' )
      AND prod~externalproductgroup = '1400'
      AND b~soldtoparty NOT IN @lr_excluded_cust
      AND prod~externalproductgroup NOT IN ( '2100', '2200', '5000', '5004' )
      AND b~distributionchannel IN ( '10' , '20'  )

    GROUP BY
        b~billingdocument,
        prod~externalproductgroup,
        ext_txt~externalproductgroupname,
        b~billingquantityunit

    INTO TABLE @it_cheeyar_raw.



    DATA lv_factor_cheeyar TYPE p LENGTH 5 DECIMALS 2 VALUE '0.80'.

    DATA lt_compressed_chy LIKE it_cheeyar_raw.
    DATA ls_collect_chy LIKE LINE OF it_cheeyar_raw.


    DATA: lt_profitz_chy TYPE TABLE OF ty_profitz,
          ls_profitz_chy TYPE ty_profitz.


    LOOP AT it_cheeyar_raw ASSIGNING FIELD-SYMBOL(<fs_cheeyar>).

      IF io_companycode = '1000' "Or hardcoded '1000' depending on your global check variables
      AND <fs_cheeyar>-billingquantityunit = 'KG'.

        <fs_cheeyar>-qty_today            = <fs_cheeyar>-qty_today / 1000.
        <fs_cheeyar>-qty_month            = <fs_cheeyar>-qty_month / 1000.
        <fs_cheeyar>-billingquantityunit  = 'MT'.

      ELSEIF io_companycode = '2000'
      AND <fs_cheeyar>-billingquantityunit = 'L'.

        <fs_cheeyar>-qty_today            = <fs_cheeyar>-qty_today * lv_factor_cheeyar.
        <fs_cheeyar>-qty_month            = <fs_cheeyar>-qty_month * lv_factor_cheeyar.
        <fs_cheeyar>-billingquantityunit  = 'KG'.

      ENDIF.

      CLEAR ls_collect_chy.
      ls_collect_chy = CORRESPONDING #( <fs_cheeyar> ).
      COLLECT ls_collect_chy INTO lt_compressed_chy.


    ENDLOOP.

    it_cheeyar_raw = lt_compressed_chy.
    " --- Aggregate to Summary Level First ---
    DATA: it_cheeyar TYPE TABLE OF ty_summary.

    SELECT
        r~externalproductgroup,
        r~externalproductgroupname,
        r~billingquantityunit,
        SUM( r~qty_today ) AS qty_today,
        SUM( r~qty_month ) AS qty_month,
        SUM( r~net_month ) AS net_month
    FROM @it_cheeyar_raw AS r
    GROUP BY
        r~externalproductgroup,
        r~externalproductgroupname,
        r~billingquantityunit
    INTO TABLE @it_cheeyar.
*
*    " --- Calculate Profit at the Summary Level ---
*    LOOP AT it_cheeyar INTO DATA(ls_ch_sum).
*
*      READ TABLE lt_cogm INTO ls_cogm
*           WITH KEY externalproductgroup = ls_ch_sum-externalproductgroup.
*
*      IF sy-subrc = 0.
*        lv_cogm    = ls_cogm-cogm.
*        lv_freight = ls_cogm-freight.
*      ELSE.
*        lv_cogm    = 0.
*        lv_freight = 0.
*      ENDIF.
*
*      ls_ch_sum-profit = ls_ch_sum-net_month - lv_cogm - lv_freight.
*
*      IF ls_ch_sum-net_month <> 0.
*        ls_ch_sum-gpr = ( ls_ch_sum-profit * 100 ) / ls_ch_sum-net_month.
*      ENDIF.
*
*      MODIFY it_cheeyar FROM ls_ch_sum.
*    ENDLOOP.

    SELECT
        externalproductgroup,
        sum( AssessableValue ) as netvalue,
        SUM( totalprofitvalue ) AS profitvalue
    FROM z_ysd24_n
    WHERE salesorganization   = '1000'
      AND externalproductgroup = '1400'
      AND customernumber NOT IN @lr_excluded_cust
      AND distributionchannel  IN ( '10', '20' )
        AND billingdocumenttype NOT IN ( 'L2', 'G2' )
         AND plant IN ( '1006', '1008' )
      AND invoicedate BETWEEN @lv_first_day AND @lv_today
    GROUP BY externalproductgroup
      INTO CORRESPONDING FIELDS OF TABLE @lt_profitz_chy.


    LOOP AT it_cheeyar INTO DATA(ls_ch_z).

      READ TABLE lt_profitz_chy INTO DATA(ls_profitm_chy)
           WITH KEY externalproductgroup = ls_ch_z-externalproductgroup.

      IF sy-subrc = 0.
        ls_ch_z-profit = ls_profitm_chy-profitvalue.
        ls_ch_z-net_amnt_ysd24 = ls_profitm_chy-netvalue.
      ENDIF.

      IF ls_ch_z-net_amnt_ysd24 <> 0.
        ls_ch_z-gpr =
          ( ls_ch_z-profit / ls_ch_z-net_amnt_ysd24 ) * 100.
      ENDIF.

      MODIFY it_cheeyar FROM ls_ch_z.

    ENDLOOP.


*    SELECT hierarchynodeval
*    FROM i_financialstatementhiernode
*    WHERE financialstatementhierarchy = 'MPM'
*      AND parentnode = '029'
*    INTO TABLE @DATA(it_029).
*
*
*
*    DATA lt_gl_029 TYPE TABLE OF i_journalentryitem-glaccount.
*
*    LOOP AT it_029 INTO DATA(ls_029).
*
*      DATA(lv_gl_029) = |{ ls_029-hierarchynodeval ALPHA = IN WIDTH = 10 }|.
*
*      APPEND lv_gl_029 TO lt_gl_029.
*
*    ENDLOOP.
*
*    DELETE ADJACENT DUPLICATES FROM lt_gl_029.
*
*
*
*    DATA lv_selling_value TYPE i_journalentryitem-amountincompanycodecurrency.
*
*    IF lt_gl_029 IS NOT INITIAL.
*
*      SELECT amountincompanycodecurrency
*      FROM i_journalentryitem
*      FOR ALL ENTRIES IN @lt_gl_029
*      WHERE companycode = @io_companycode
*        AND ledger      = '0L'
*        AND glaccount   = @lt_gl_029-table_line
*        AND postingdate BETWEEN @lv_first_day AND @lv_today
*      INTO TABLE @DATA(lt_journal_029).
*
*      lv_selling_value =
*        REDUCE i_journalentryitem-amountincompanycodecurrency(
*          INIT total = 0
*          FOR ls_sell IN lt_journal_029
*          NEXT total = total + ls_sell-amountincompanycodecurrency
*        ).
*
*    ENDIF.
*
*    lv_selling_value = abs( lv_selling_value ).

    SELECT hierarchynodeval
    FROM i_financialstatementhiernode
    WHERE financialstatementhierarchy = 'MPM'
      AND parentnode = '029'
    INTO TABLE @DATA(it_029).



    DATA lt_gl_029 TYPE TABLE OF i_journalentryitem-glaccount.

    LOOP AT it_029 INTO DATA(ls_029).

      DATA(lv_gl_029) = |{ ls_029-hierarchynodeval ALPHA = OUT }|.
      CONDENSE lv_gl_029 NO-GAPS.

      APPEND lv_gl_029 TO lt_gl_029.

    ENDLOOP.

    SORT lt_gl_029.
    DELETE ADJACENT DUPLICATES FROM lt_gl_029.

    DATA lv_selling_value TYPE zi_2123_user_dev_c-amountinloacalcurr.

    IF lt_gl_029 IS NOT INITIAL.

      SELECT glaccount,
        amountinloacalcurr
        FROM zi_2123_user_dev_c
        FOR ALL ENTRIES IN @lt_gl_029
        WHERE companycode  = @io_companycode
        AND glaccount    = @lt_gl_029-table_line
        AND fiscayear    = @lv_fisc_year
        AND fiscalperiod = @lv_fisc_period
        INTO TABLE @DATA(lt_journal_029).

      lv_selling_value =
        REDUCE zi_2123_user_dev_c-amountinloacalcurr(
          INIT total = 0
          FOR ls_sell IN lt_journal_029
          NEXT total = total + ls_sell-amountinloacalcurr
        ).

    ENDIF.

    lv_selling_value = abs( lv_selling_value ).
    "--------------------------------------------------------
    " Fiscal Year Data (029)
    "--------------------------------------------------------

    DATA:
      lv_total_fy_029   TYPE zi_2123_user_dev_c-amountinloacalcurr,
      lv_fiscal_avg_029 TYPE p LENGTH 16 DECIMALS 2,
      lv_month_029      TYPE i,
      lv_fy_month_029   TYPE i.

    lv_month_029 = lv_today+4(2).

    " Removed unused lv_year_start_029 and lv_year_029

    IF lt_gl_029 IS NOT INITIAL.

      SELECT glaccount,
             fiscayear,
             fiscalperiod,
             amountinloacalcurr
        FROM zi_2123_user_dev_c
        FOR ALL ENTRIES IN @lt_gl_029
        WHERE companycode  = @io_companycode
          AND glaccount    = @lt_gl_029-table_line
          AND fiscayear    = @lv_fisc_year
          AND fiscalperiod <= @lv_fisc_period " <--- YTD filter
        INTO TABLE @DATA(lt_journal_fy_029).

    ENDIF.

    lv_total_fy_029 =
      REDUCE zi_2123_user_dev_c-amountinloacalcurr(
        INIT total = 0
        FOR ls IN lt_journal_fy_029
        NEXT total = total + ls-amountinloacalcurr
      ).

    IF lv_month_029 >= 4.
      lv_fy_month_029 = lv_month_029 - 3.
    ELSE.
      lv_fy_month_029 = lv_month_029 + 9.
    ENDIF.

    IF lv_fy_month_029 > 0.
      lv_fiscal_avg_029 =
        lv_total_fy_029 / lv_fy_month_029.
    ENDIF.

    "--------------------------------------------------------
    " Month-wise aggregation (029)
    "--------------------------------------------------------

    TYPES:
      BEGIN OF ty_month_sum_029,
        year   TYPE zi_2123_user_dev_c-fiscayear,
        period TYPE zi_2123_user_dev_c-fiscalperiod,
        amount TYPE zi_2123_user_dev_c-amountinloacalcurr,
      END OF ty_month_sum_029.

    DATA:
      lt_month_sum_029 TYPE TABLE OF ty_month_sum_029,
      ls_month_sum_029 TYPE ty_month_sum_029.

    FIELD-SYMBOLS:
      <fs_month_029> TYPE ty_month_sum_029.

    LOOP AT lt_journal_fy_029 INTO DATA(ls_journal_029).

      READ TABLE lt_month_sum_029 ASSIGNING <fs_month_029>
        WITH KEY year   = ls_journal_029-fiscayear
                 period = ls_journal_029-fiscalperiod.

      IF sy-subrc = 0.
        <fs_month_029>-amount =
          <fs_month_029>-amount
          + ls_journal_029-amountinloacalcurr.
      ELSE.
        ls_month_sum_029-year   = ls_journal_029-fiscayear.
        ls_month_sum_029-period = ls_journal_029-fiscalperiod.
        ls_month_sum_029-amount = ls_journal_029-amountinloacalcurr.

        APPEND ls_month_sum_029 TO lt_month_sum_029.
      ENDIF.

    ENDLOOP.

    "--------------------------------------------------------
    " Lowest Month (029)
    "--------------------------------------------------------

    DATA:
      lv_lowest_amt_029   TYPE zi_2123_user_dev_c-amountinloacalcurr,
      lv_lowest_month_029 TYPE string,
      lv_cal_year_029     TYPE i,
      lv_cal_month_029    TYPE i.

    SORT lt_month_sum_029 BY amount ASCENDING.

    READ TABLE lt_month_sum_029 INTO DATA(ls_low_029) INDEX 1.

    IF sy-subrc = 0.

      lv_lowest_amt_029 = ls_low_029-amount.

      " Translate V3 Fiscal Period to Calendar Date
      lv_cal_year_029  = ls_low_029-year.
      lv_cal_month_029 = ls_low_029-period + 3.

      IF lv_cal_month_029 > 12.
        lv_cal_month_029 = lv_cal_month_029 - 12.
        lv_cal_year_029  = lv_cal_year_029 + 1.
      ENDIF.

      lv_lowest_month_029 =
        |01.{ lv_cal_month_029 WIDTH = 2 PAD = '0' ALIGN = RIGHT }.{ lv_cal_year_029 }|.

    ENDIF.

*    SELECT hierarchynodeval
*    FROM i_financialstatementhiernode
*    WHERE financialstatementhierarchy = 'MPM'
*      AND parentnode = '028'
*    INTO TABLE @DATA(it_028).
*
*
*
*    DATA lt_gl_028 TYPE TABLE OF i_journalentryitem-glaccount.
*
*    LOOP AT it_028 INTO DATA(ls_028).
*
*      DATA(lv_gl_028) =
*        |{ ls_028-hierarchynodeval ALPHA = IN WIDTH = 10 }|.
*
*      APPEND lv_gl_028 TO lt_gl_028.
*
*    ENDLOOP.
*
*    DELETE ADJACENT DUPLICATES FROM lt_gl_028.
*
*
*
*    DATA lv_value_028 TYPE i_journalentryitem-amountincompanycodecurrency.
*
*    IF lt_gl_028 IS NOT INITIAL.
*
*      SELECT amountincompanycodecurrency
*      FROM i_journalentryitem
*      FOR ALL ENTRIES IN @lt_gl_028
*      WHERE companycode = @io_companycode
*        AND ledger      = '0L'
*        AND glaccount   = @lt_gl_028-table_line
*        AND postingdate BETWEEN @lv_first_day AND @lv_today
*      INTO TABLE @DATA(lt_journal_028).
*
*      lv_value_028 =
*        REDUCE i_journalentryitem-amountincompanycodecurrency(
*          INIT total = 0
*          FOR ls028 IN lt_journal_028
*          NEXT total = total + ls028-amountincompanycodecurrency
*        ).
*
*    ENDIF.
*
*    lv_value_028 = abs( lv_value_028 ).

    "----------------------------------BY AT 03/06/2026-------------------------------

    SELECT hierarchynodeval
    FROM i_financialstatementhiernode
    WHERE financialstatementhierarchy = 'MPM'
      AND parentnode = '028'
    INTO TABLE @DATA(it_028).

    DATA lt_gl_028 TYPE TABLE OF zi_2123_user_dev_c-glaccount.

    LOOP AT it_028 INTO DATA(ls_028).

      DATA(lv_gl_028) =
        |{ ls_028-hierarchynodeval ALPHA = OUT }|.
      CONDENSE lv_gl_028 NO-GAPS.

      APPEND lv_gl_028 TO lt_gl_028.

    ENDLOOP.

    SORT lt_gl_028.
    DELETE ADJACENT DUPLICATES FROM lt_gl_028.

    DATA lv_value_028 TYPE zi_2123_user_dev_c-amountinloacalcurr.

    IF lt_gl_028 IS NOT INITIAL.

      SELECT glaccount,
        amountinloacalcurr
        FROM zi_2123_user_dev_c
        FOR ALL ENTRIES IN @lt_gl_028
        WHERE companycode  = @io_companycode
        AND glaccount    = @lt_gl_028-table_line
        AND fiscayear    = @lv_fisc_year
        AND fiscalperiod = @lv_fisc_period
        INTO TABLE @DATA(lt_journal_028).

      lv_value_028 =
        REDUCE zi_2123_user_dev_c-amountinloacalcurr(
          INIT total = 0
          FOR ls028 IN lt_journal_028
          NEXT total = total + ls028-amountinloacalcurr
        ).

    ENDIF.

    lv_value_028 = abs( lv_value_028 ).

    "--------------------------------------------------------
    " Fiscal Year Data (028)
    "--------------------------------------------------------

    DATA:
      lv_total_fy_028   TYPE zi_2123_user_dev_c-amountinloacalcurr,
      lv_fiscal_avg_028 TYPE p LENGTH 16 DECIMALS 2,
      lv_month_028      TYPE i,
      lv_fy_month_028   TYPE i.

    lv_month_028 = lv_today+4(2).

    " NOTE: Removed lv_year_start_028 and lv_year_028 since
    " we now filter by fiscayear instead of postingdate.

    IF lt_gl_028 IS NOT INITIAL.

      SELECT glaccount,
             fiscayear,
             fiscalperiod,
             amountinloacalcurr
        FROM zi_2123_user_dev_c
        FOR ALL ENTRIES IN @lt_gl_028
        WHERE companycode  = @io_companycode
          AND glaccount    = @lt_gl_028-table_line
          AND fiscayear    = @lv_fisc_year
          AND fiscalperiod <= @lv_fisc_period " <--- YTD filter
        INTO TABLE @DATA(lt_journal_fy_028).

    ENDIF.

    lv_total_fy_028 =
      REDUCE zi_2123_user_dev_c-amountinloacalcurr(
        INIT total = 0
        FOR ls1 IN lt_journal_fy_028
        NEXT total = total + ls1-amountinloacalcurr
      ).

    IF lv_month_028 >= 4.
      lv_fy_month_028 = lv_month_028 - 3.
    ELSE.
      lv_fy_month_028 = lv_month_028 + 9.
    ENDIF.

    IF lv_fy_month_028 > 0.
      lv_fiscal_avg_028 =
        lv_total_fy_028 / lv_fy_month_028.
    ENDIF.

    "--------------------------------------------------------
    " Month-wise aggregation (028)
    "--------------------------------------------------------

    TYPES:
      BEGIN OF ty_month_sum_028,
        year   TYPE zi_2123_user_dev_c-fiscayear,
        period TYPE zi_2123_user_dev_c-fiscalperiod,
        amount TYPE zi_2123_user_dev_c-amountinloacalcurr,
      END OF ty_month_sum_028.

    DATA:
      lt_month_sum_028 TYPE TABLE OF ty_month_sum_028,
      ls_month_sum_028 TYPE ty_month_sum_028.

    FIELD-SYMBOLS:
      <fs_month_028> TYPE ty_month_sum_028.

    LOOP AT lt_journal_fy_028 INTO DATA(ls_journal_028).

      READ TABLE lt_month_sum_028 ASSIGNING <fs_month_028>
        WITH KEY year   = ls_journal_028-fiscayear
                 period = ls_journal_028-fiscalperiod.

      IF sy-subrc = 0.
        <fs_month_028>-amount =
          <fs_month_028>-amount
          + ls_journal_028-amountinloacalcurr.
      ELSE.
        ls_month_sum_028-year   = ls_journal_028-fiscayear.
        ls_month_sum_028-period = ls_journal_028-fiscalperiod.
        ls_month_sum_028-amount = ls_journal_028-amountinloacalcurr.

        APPEND ls_month_sum_028 TO lt_month_sum_028.
      ENDIF.

    ENDLOOP.

    "--------------------------------------------------------
    " Lowest Month (028)
    "--------------------------------------------------------

    DATA:
      lv_lowest_amt_028   TYPE zi_2123_user_dev_c-amountinloacalcurr,
      lv_lowest_month_028 TYPE string,
      lv_cal_year_028     TYPE i,
      lv_cal_month_028    TYPE i.

    SORT lt_month_sum_028 BY amount ASCENDING.

    READ TABLE lt_month_sum_028 INTO DATA(ls_low_028) INDEX 1.

    IF sy-subrc = 0.

      lv_lowest_amt_028 = ls_low_028-amount.

      " Translate V3 Fiscal Period to Calendar Date
      lv_cal_year_028  = ls_low_028-year.
      lv_cal_month_028 = ls_low_028-period + 3.

      IF lv_cal_month_028 > 12.
        lv_cal_month_028 = lv_cal_month_028 - 12.
        lv_cal_year_028  = lv_cal_year_028 + 1.
      ENDIF.

      lv_lowest_month_028 =
        |01.{ lv_cal_month_028 WIDTH = 2 PAD = '0' ALIGN = RIGHT }.{ lv_cal_year_028 }|.

    ENDIF.

*    SELECT hierarchynodeval
*    FROM i_financialstatementhiernode
*    WHERE financialstatementhierarchy = 'MPM'
*      AND parentnode = '020'
*    INTO TABLE @DATA(it_020).
*
*
*
*    DATA lt_gl_020 TYPE TABLE OF i_journalentryitem-glaccount.
*
*    LOOP AT it_020 INTO DATA(ls_020).
*
*      DATA(lv_gl_020) =
*        |{ ls_020-hierarchynodeval ALPHA = IN WIDTH = 10 }|.
*
*      APPEND lv_gl_020 TO lt_gl_020.
*
*    ENDLOOP.
*
*    DELETE ADJACENT DUPLICATES FROM lt_gl_020.
*
*
*
*    DATA lv_value_020 TYPE i_journalentryitem-amountincompanycodecurrency.
*
*    IF lt_gl_020 IS NOT INITIAL.
*
*      SELECT amountincompanycodecurrency
*      FROM i_journalentryitem
*      FOR ALL ENTRIES IN @lt_gl_020
*      WHERE companycode = @io_companycode
*        AND ledger      = '0L'
*        AND glaccount   = @lt_gl_020-table_line
*        AND postingdate BETWEEN @lv_first_day AND @lv_today
*      INTO TABLE @DATA(lt_journal_020).
*
*      lv_value_020 =
*        REDUCE i_journalentryitem-amountincompanycodecurrency(
*          INIT total = 0
*          FOR ls020 IN lt_journal_020
*          NEXT total = total + ls020-amountincompanycodecurrency
*        ).
*
*    ENDIF.
*
*    lv_value_020 = abs( lv_value_028 ).

    "----------------------------------BY AT 03/06/2026-------------------------------

    SELECT hierarchynodeval
    FROM i_financialstatementhiernode
    WHERE financialstatementhierarchy = 'MPM'
      AND parentnode = '020'
    INTO TABLE @DATA(it_020).



    DATA lt_gl_020 TYPE TABLE OF i_journalentryitem-glaccount.

    LOOP AT it_020 INTO DATA(ls_020).

      DATA(lv_gl_020) =
        |{ ls_020-hierarchynodeval ALPHA = OUT }|.
      CONDENSE lv_gl_020 NO-GAPS.

      APPEND lv_gl_020 TO lt_gl_020.

      SORT lt_gl_020.
    ENDLOOP.

    DELETE ADJACENT DUPLICATES FROM lt_gl_020.

    DATA lv_value_020 TYPE zi_2123_user_dev_c-amountinloacalcurr.

    IF lt_gl_020 IS NOT INITIAL.

      SELECT glaccount,
         amountinloacalcurr
         FROM zi_2123_user_dev_c
         FOR ALL ENTRIES IN @lt_gl_020
         WHERE companycode  = @io_companycode
         AND glaccount    = @lt_gl_020-table_line
         AND fiscayear    = @lv_fisc_year
         AND fiscalperiod = @lv_fisc_period
         INTO TABLE @DATA(lt_journal_020).

      lv_value_020 =
        REDUCE zi_2123_user_dev_c-amountinloacalcurr(
          INIT total = 0
          FOR ls020 IN lt_journal_020
          NEXT total = total + ls020-amountinloacalcurr
        ).

    ENDIF.

    lv_value_020 = abs( lv_value_020 ).

    "--------------------------------------------------------
    " Fiscal Year Data (020)
    "--------------------------------------------------------

    DATA:
      lv_total_fy_020   TYPE zi_2123_user_dev_c-amountinloacalcurr,
      lv_fiscal_avg_020 TYPE p LENGTH 16 DECIMALS 2,
      lv_month_020      TYPE i,
      lv_fy_month_020   TYPE i.

    lv_month_020 = lv_today+4(2).

    " Removed unused lv_year_start_020 and lv_year_020

    IF lt_gl_020 IS NOT INITIAL.

      SELECT glaccount,
             fiscayear,
             fiscalperiod,
             amountinloacalcurr
        FROM zi_2123_user_dev_c
        FOR ALL ENTRIES IN @lt_gl_020
        WHERE companycode  = @io_companycode
          AND glaccount    = @lt_gl_020-table_line
          AND fiscayear    = @lv_fisc_year
          AND fiscalperiod <= @lv_fisc_period " <--- YTD filter
        INTO TABLE @DATA(lt_journal_fy_020).

    ENDIF.

    lv_total_fy_020 =
      REDUCE zi_2123_user_dev_c-amountinloacalcurr(
        INIT total = 0
        FOR ls2 IN lt_journal_fy_020
        NEXT total = total + ls2-amountinloacalcurr
      ).

    IF lv_month_020 >= 4.
      lv_fy_month_020 = lv_month_020 - 3.
    ELSE.
      lv_fy_month_020 = lv_month_020 + 9.
    ENDIF.

    IF lv_fy_month_020 > 0.
      lv_fiscal_avg_020 =
        lv_total_fy_020 / lv_fy_month_020.
    ENDIF.

    "--------------------------------------------------------
    " Month-wise aggregation (020)
    "--------------------------------------------------------

    TYPES:
      BEGIN OF ty_month_sum_020,
        year   TYPE zi_2123_user_dev_c-fiscayear,
        period TYPE zi_2123_user_dev_c-fiscalperiod,
        amount TYPE zi_2123_user_dev_c-amountinloacalcurr,
      END OF ty_month_sum_020.

    DATA:
      lt_month_sum_020 TYPE TABLE OF ty_month_sum_020,
      ls_month_sum_020 TYPE ty_month_sum_020.

    FIELD-SYMBOLS:
      <fs_month_020> TYPE ty_month_sum_020.

    LOOP AT lt_journal_fy_020 INTO DATA(ls_journal_020).

      READ TABLE lt_month_sum_020 ASSIGNING <fs_month_020>
        WITH KEY year   = ls_journal_020-fiscayear
                 period = ls_journal_020-fiscalperiod.

      IF sy-subrc = 0.
        <fs_month_020>-amount =
          <fs_month_020>-amount
          + ls_journal_020-amountinloacalcurr.
      ELSE.
        ls_month_sum_020-year   = ls_journal_020-fiscayear.
        ls_month_sum_020-period = ls_journal_020-fiscalperiod.
        ls_month_sum_020-amount = ls_journal_020-amountinloacalcurr.

        APPEND ls_month_sum_020 TO lt_month_sum_020.
      ENDIF.

    ENDLOOP.

    "--------------------------------------------------------
    " Lowest Month (020)
    "--------------------------------------------------------

    DATA:
      lv_lowest_amt_020   TYPE zi_2123_user_dev_c-amountinloacalcurr,
      lv_lowest_month_020 TYPE string,
      lv_cal_year_020     TYPE i,
      lv_cal_month_020    TYPE i.

    SORT lt_month_sum_020 BY amount ASCENDING.

    READ TABLE lt_month_sum_020 INTO DATA(ls_low_020) INDEX 1.

    IF sy-subrc = 0.

      lv_lowest_amt_020 = ls_low_020-amount.

      " Translate V3 Fiscal Period to Calendar Date
      lv_cal_year_020  = ls_low_020-year.
      lv_cal_month_020 = ls_low_020-period + 3.

      IF lv_cal_month_020 > 12.
        lv_cal_month_020 = lv_cal_month_020 - 12.
        lv_cal_year_020  = lv_cal_year_020 + 1.
      ENDIF.

      lv_lowest_month_020 =
        |01.{ lv_cal_month_020 WIDTH = 2 PAD = '0' ALIGN = RIGHT }.{ lv_cal_year_020 }|.

    ENDIF.

*    """""""""""""""""""""""""""""""""""""""""""21 and 31
*    "--------------------------------------------------------
*    " GL Accounts for 028 + 031 + 021
*    "--------------------------------------------------------
*
*    SELECT hierarchynodeval
*      FROM i_financialstatementhiernode
*      WHERE financialstatementhierarchy = 'MPM'
*        AND parentnode IN (  '031', '021' )
*      INTO TABLE @DATA(it_grp_all).
*
*
*    DATA lt_gl_all TYPE TABLE OF i_journalentryitem-glaccount.
*
*    LOOP AT it_grp_all INTO DATA(ls_all).
*
*      DATA(lv_gl_all) =
*        |{ ls_all-hierarchynodeval ALPHA = IN WIDTH = 10 }|.
*
*      APPEND lv_gl_all TO lt_gl_all.
*
*    ENDLOOP.
*
*    SORT lt_gl_all.
*    DELETE ADJACENT DUPLICATES FROM lt_gl_all.



*"--------------------------------------------------------
*" Current Month Total
*"--------------------------------------------------------
*
*DATA lv_value_all TYPE i_journalentryitem-AmountInCompanyCodeCurrency.
*
*IF lt_gl_all IS NOT INITIAL.
*
*  SELECT AmountInCompanyCodeCurrency
*    FROM I_JournalEntryItem
*    FOR ALL ENTRIES IN @lt_gl_all
*    WHERE CompanyCode = @io_companycode
*      AND Ledger      = '0L'
*      AND GLAccount   = @lt_gl_all-table_line
*      AND PostingDate BETWEEN @lv_first_day AND @lv_today
*    INTO TABLE @DATA(lt_journal_all).
*
*  lv_value_all =
*    REDUCE i_journalentryitem-AmountInCompanyCodeCurrency(
*      INIT total = 0
*      FOR ls_all_amt IN lt_journal_all
*      NEXT total =
*        total + ls_all_amt-AmountInCompanyCodeCurrency
*    ).
*
*ENDIF.
*
*lv_value_all = abs( lv_value_all ).

    "----------------------------------BY AT 03/06/2026-------------------------------

    "--------------------------------------------------------
    " GL Accounts for  031 + 021
    "--------------------------------------------------------

    SELECT hierarchynodeval
      FROM i_financialstatementhiernode
      WHERE financialstatementhierarchy = 'MPM'
        AND parentnode IN (  '031', '021' )
      INTO TABLE @DATA(it_grp_all).

    DATA lt_gl_all TYPE TABLE OF zi_2123_user_dev_c-glaccount.

    LOOP AT it_grp_all INTO DATA(ls_all).

      DATA(lv_gl_all) = |{ ls_all-hierarchynodeval ALPHA = OUT }|.
      CONDENSE lv_gl_all NO-GAPS.

      APPEND lv_gl_all TO lt_gl_all.

    ENDLOOP.

    SORT lt_gl_all.
    DELETE ADJACENT DUPLICATES FROM lt_gl_all.

    "--------------------------------------------------------
    " Current Month Total
    "--------------------------------------------------------

    DATA lv_value_all TYPE zi_2123_user_dev_c-amountinloacalcurr.

    IF lt_gl_all IS NOT INITIAL.

      SELECT glaccount,
        amountinloacalcurr
        FROM zi_2123_user_dev_c
        FOR ALL ENTRIES IN @lt_gl_all
        WHERE companycode  = @io_companycode
        AND glaccount    = @lt_gl_all-table_line
        AND fiscayear    = @lv_fisc_year
        AND fiscalperiod = @lv_fisc_period
        INTO TABLE @DATA(lt_journal_all).

      lv_value_all =
        REDUCE zi_2123_user_dev_c-amountinloacalcurr(
          INIT total = 0
          FOR ls_all_amt IN lt_journal_all
          NEXT total =
            total + ls_all_amt-amountinloacalcurr
        ).

    ENDIF.

    lv_value_all = abs( lv_value_all ).


    "--------------------------------------------------------
    " Fiscal Year Data
    "--------------------------------------------------------

    " Ensure types match your new CDS View
    DATA:
      lv_total_fy_all   TYPE zi_2123_user_dev_c-amountinloacalcurr,
      lv_fiscal_avg_all TYPE p LENGTH 16 DECIMALS 2,
      lv_month_all      TYPE i,
      lv_fy_month_all   TYPE i.

    lv_month_all = lv_today+4(2).
    DATA(lv_year_all) = lv_today(4).

    IF lv_month_all < 4.
      lv_year_all = lv_year_all - 1.
    ENDIF.


    IF lt_gl_all IS NOT INITIAL.

      SELECT glaccount,
             fiscayear,
             fiscalperiod,
             amountinloacalcurr
        FROM zi_2123_user_dev_c
        FOR ALL ENTRIES IN @lt_gl_all
        WHERE companycode  = @io_companycode
          AND glaccount    = @lt_gl_all-table_line
          AND fiscayear    <= @lv_fisc_year
        INTO TABLE @DATA(lt_journal_fy_all).

    ENDIF.

    lv_total_fy_all =
      REDUCE zi_2123_user_dev_c-amountinloacalcurr(
        INIT total = 0
        FOR ls13 IN lt_journal_fy_all
        NEXT total =
          total + ls13-amountinloacalcurr
      ).

    IF lv_month_all >= 4.
      lv_fy_month_all = lv_month_all - 3.
    ELSE.
      lv_fy_month_all = lv_month_all + 9.
    ENDIF.

    IF lv_fy_month_all > 0.
      lv_fiscal_avg_all =
        lv_total_fy_all / lv_fy_month_all.
    ENDIF.

    "--------------------------------------------------------
    " Month-wise aggregation
    "--------------------------------------------------------

    " 3. ALIGNED types with CDS fields instead of postingdate
    TYPES:
      BEGIN OF ty_month_sum_all,
        year   TYPE zi_2123_user_dev_c-fiscayear,
        period TYPE zi_2123_user_dev_c-fiscalperiod,
        amount TYPE zi_2123_user_dev_c-amountinloacalcurr,
      END OF ty_month_sum_all.

    DATA:
      lt_month_sum_all TYPE TABLE OF ty_month_sum_all,
      ls_month_sum_all TYPE ty_month_sum_all.

    FIELD-SYMBOLS:
      <fs_month_all> TYPE ty_month_sum_all.

    LOOP AT lt_journal_fy_all INTO DATA(ls_journal_all).

      " Read based on Fiscal Year and Period
      READ TABLE lt_month_sum_all ASSIGNING <fs_month_all>
        WITH KEY year   = ls_journal_all-fiscayear
                 period = ls_journal_all-fiscalperiod.

      IF sy-subrc = 0.
        <fs_month_all>-amount =
          <fs_month_all>-amount
          + ls_journal_all-amountinloacalcurr.
      ELSE.
        ls_month_sum_all-year   = ls_journal_all-fiscayear.
        ls_month_sum_all-period = ls_journal_all-fiscalperiod.
        ls_month_sum_all-amount = ls_journal_all-amountinloacalcurr.

        APPEND ls_month_sum_all TO lt_month_sum_all.
      ENDIF.

    ENDLOOP.

    "--------------------------------------------------------
    " Lowest Month
    "--------------------------------------------------------

    DATA:
      lv_lowest_amt_all   TYPE zi_2123_user_dev_c-amountinloacalcurr,
      lv_lowest_month_all TYPE string,
      lv_cal_year         TYPE i.

    SORT lt_month_sum_all BY amount ASCENDING.

    READ TABLE lt_month_sum_all
      INTO DATA(ls_low_all)
      INDEX 1.

    IF sy-subrc = 0.

      lv_lowest_amt_all = ls_low_all-amount.

      " 4. TRANSLATE V3 Fiscal Period back into a Calendar Month/Year
      lv_cal_year  = ls_low_all-year.
      lv_cal_month = ls_low_all-period + 3.

      " If the shifted month pushes past December, it belongs to the next calendar year
      IF lv_cal_month > 12.
        lv_cal_month = lv_cal_month - 12.
        lv_cal_year  = lv_cal_year + 1.
      ENDIF.

      " Pad the month with a leading zero if necessary (e.g., '4' becomes '04')
      lv_lowest_month_all = |01.{ lv_cal_month WIDTH = 2 PAD = '0' ALIGN = RIGHT }.{ lv_cal_year }|.

    ENDIF.


    "----------------------------------BY AT 03/06/2026 FINISH-------------------------------"

    DATA:
      lv_first_day_curr TYPE d,
      lv_last_day_curr  TYPE d,
      lv_first_day_last TYPE d,
      lv_last_day_last  TYPE d.

    " current month first day
    lv_first_day_curr = |{ lv_today(6) }01|.

    " current month last day
    lv_last_day_curr = lv_first_day_curr + 31.
    lv_last_day_curr+6(2) = '31'.

    " last month calculation
    lv_first_day_last = lv_first_day_curr - 1.
    lv_first_day_last+6(2) = '01'.

    lv_last_day_last = lv_first_day_curr - 1.

    SELECT
    billingquantityunit,
        " current month quantity
        SUM(
            CASE
                WHEN billingdocumentdate BETWEEN @lv_first_day_curr AND @lv_today
                THEN billingquantity
                ELSE 0
            END
        ) AS qty_curr_month,


        " current month gross value
        SUM(
            CASE
                WHEN billingdocumentdate BETWEEN @lv_first_day_curr AND @lv_today
                THEN netamountindisplaycurrency
                ELSE 0
            END
        ) AS gross_curr_month,


        " last month quantity
        SUM(
            CASE
                WHEN billingdocumentdate BETWEEN @lv_first_day_last AND @lv_last_day_last
                THEN billingquantity
                ELSE 0
            END
        ) AS qty_last_month,


        " last month gross value
        SUM(
            CASE
                WHEN billingdocumentdate BETWEEN @lv_first_day_last AND @lv_last_day_last
                THEN netamountindisplaycurrency
                ELSE 0
            END
        ) AS gross_last_month


    FROM i_billingdocumentitemcube(

            p_exchangeratetype = 'M',
            p_displaycurrency  = 'INR'

         )

    WHERE companycode        = @io_companycode
      AND billingdocumenttype = 'CBRE'

      GROUP BY
      billingquantityunit

    INTO @DATA(ls_cbre_summary).
    ENDSELECT.

    DATA:
      lv_first_curr TYPE d,
      lv_last_curr  TYPE d,

      lv_first_m1   TYPE d,
      lv_last_m1    TYPE d,

      lv_first_m2   TYPE d,
      lv_last_m2    TYPE d.


    " current month
    lv_first_curr = |{ lv_today(6) }01|.
    lv_last_curr  = lv_today.


    " previous month
    lv_first_m1 = lv_first_curr - 1.
    lv_first_m1+6(2) = '01'.

    lv_last_m1 = lv_first_curr - 1.


    " 2nd previous month
    lv_first_m2 = lv_first_m1 - 1.
    lv_first_m2+6(2) = '01'.

    lv_last_m2 = lv_first_m1 - 1.



    SELECT
        glaccount,

        SUM(
            CASE
                WHEN postingdate BETWEEN @lv_first_curr AND @lv_last_curr
                THEN amountincompanycodecurrency
                ELSE 0
            END
        ) AS mar_value,

        SUM(
            CASE
                WHEN postingdate BETWEEN @lv_first_m1 AND @lv_last_m1
                THEN amountincompanycodecurrency
                ELSE 0
            END
        ) AS feb_value,

        SUM(
            CASE
                WHEN postingdate BETWEEN @lv_first_m2 AND @lv_last_m2
                THEN amountincompanycodecurrency
                ELSE 0
            END
        ) AS jan_value

    FROM i_journalentryitem

    WHERE companycode = @io_companycode
      AND ledger      = '0L'
      AND glaccount   IN (
            '0000310007',
            '0000310013',
            '0000400071',
            '0000420003'   " NEW GL
          )

    GROUP BY glaccount

    INTO TABLE @DATA(lt_gl_3month).


    DATA:
      lv_mar_7  TYPE i_journalentryitem-amountincompanycodecurrency,
      lv_feb_7  TYPE i_journalentryitem-amountincompanycodecurrency,
      lv_jan_7  TYPE i_journalentryitem-amountincompanycodecurrency,

      lv_mar_13 TYPE i_journalentryitem-amountincompanycodecurrency,
      lv_feb_13 TYPE i_journalentryitem-amountincompanycodecurrency,
      lv_jan_13 TYPE i_journalentryitem-amountincompanycodecurrency,

      lv_mar_71 TYPE i_journalentryitem-amountincompanycodecurrency,
      lv_feb_71 TYPE i_journalentryitem-amountincompanycodecurrency,
      lv_jan_71 TYPE i_journalentryitem-amountincompanycodecurrency,
      lv_mar_03 TYPE i_journalentryitem-amountincompanycodecurrency,
      lv_feb_03 TYPE i_journalentryitem-amountincompanycodecurrency,
      lv_jan_03 TYPE i_journalentryitem-amountincompanycodecurrency.



    LOOP AT lt_gl_3month INTO DATA(ls_gl).

      CASE ls_gl-glaccount.

        WHEN '0000310007'.

          lv_mar_7  = ls_gl-mar_value .
          lv_feb_7  =  ls_gl-feb_value .
          lv_jan_7  =  ls_gl-jan_value .

        WHEN '0000310013'.

          lv_mar_13 =  ls_gl-mar_value .
          lv_feb_13 =  ls_gl-feb_value .
          lv_jan_13 =  ls_gl-jan_value .

        WHEN '0000400071'.

          lv_mar_71 = abs( ls_gl-mar_value ).
          lv_feb_71 = abs( ls_gl-feb_value ).
          lv_jan_71 = abs( ls_gl-jan_value ).

        WHEN '0000420003'.   " NEW GL

          lv_mar_03 = abs( ls_gl-mar_value ).
          lv_feb_03 = abs( ls_gl-feb_value ).
          lv_jan_03 = abs( ls_gl-jan_value ).

      ENDCASE.

    ENDLOOP.



    DATA:
      a        TYPE string,
      b        TYPE string,
      c        TYPE string,

      lv_date0 TYPE d,
      lv_date1 TYPE d,
      lv_date2 TYPE d,

      lv_m     TYPE n LENGTH 2,
      lv_y     TYPE n LENGTH 4.


    " current month
    lv_date0 = lv_today.

    " last month
    lv_date1 = lv_today(6) && '01'.
    lv_date1 = lv_date1 - 1.

    " 2nd last month
    lv_date2 = lv_date1(6) && '01'.
    lv_date2 = lv_date2 - 1.



    " current month text
    lv_m = lv_date0+4(2).
    lv_y = lv_date0(4).

    CASE lv_m.
      WHEN '01'. a = |Jan-{ lv_y }|.
      WHEN '02'. a = |Feb-{ lv_y }|.
      WHEN '03'. a = |Mar-{ lv_y }|.
      WHEN '04'. a = |Apr-{ lv_y }|.
      WHEN '05'. a = |May-{ lv_y }|.
      WHEN '06'. a = |Jun-{ lv_y }|.
      WHEN '07'. a = |Jul-{ lv_y }|.
      WHEN '08'. a = |Aug-{ lv_y }|.
      WHEN '09'. a = |Sep-{ lv_y }|.
      WHEN '10'. a = |Oct-{ lv_y }|.
      WHEN '11'. a = |Nov-{ lv_y }|.
      WHEN '12'. a = |Dec-{ lv_y }|.
    ENDCASE.



    " last month text
    lv_m = lv_date1+4(2).
    lv_y = lv_date1(4).

    CASE lv_m.
      WHEN '01'. b = |Jan-{ lv_y }|.
      WHEN '02'. b = |Feb-{ lv_y }|.
      WHEN '03'. b = |Mar-{ lv_y }|.
      WHEN '04'. b = |Apr-{ lv_y }|.
      WHEN '05'. b = |May-{ lv_y }|.
      WHEN '06'. b = |Jun-{ lv_y }|.
      WHEN '07'. b = |Jul-{ lv_y }|.
      WHEN '08'. b = |Aug-{ lv_y }|.
      WHEN '09'. b = |Sep-{ lv_y }|.
      WHEN '10'. b = |Oct-{ lv_y }|.
      WHEN '11'. b = |Nov-{ lv_y }|.
      WHEN '12'. b = |Dec-{ lv_y }|.
    ENDCASE.



    " 2nd last month text
    lv_m = lv_date2+4(2).
    lv_y = lv_date2(4).

    CASE lv_m.
      WHEN '01'. c = |Jan-{ lv_y }|.
      WHEN '02'. c = |Feb-{ lv_y }|.
      WHEN '03'. c = |Mar-{ lv_y }|.
      WHEN '04'. c = |Apr-{ lv_y }|.
      WHEN '05'. c = |May-{ lv_y }|.
      WHEN '06'. c = |Jun-{ lv_y }|.
      WHEN '07'. c = |Jul-{ lv_y }|.
      WHEN '08'. c = |Aug-{ lv_y }|.
      WHEN '09'. c = |Sep-{ lv_y }|.
      WHEN '10'. c = |Oct-{ lv_y }|.
      WHEN '11'. c = |Nov-{ lv_y }|.
      WHEN '12'. c = |Dec-{ lv_y }|.
    ENDCASE.

*SELECT
*
*    a~Material,
*
*    b~ProductGroup,
*
*    c~productgrouptext,
*
*    a~ProductionUnit AS UOM,
*
*    SUM( a~ActualDeliveredQuantity ) AS total_del_qty
*
*FROM I_ManufacturingOrder as a
*
*LEFT JOIN I_Product as b
*    ON b~Product = a~Material
*
*LEFT JOIN I_ProductGroupText_2 as c
*    ON c~ProductGroup = b~ProductGroup
*   AND c~Language = @sy-langu
*
*WHERE a~CompanyCode = @io_companycode
*and b~ProductGroup is not null
*and c~ProductGroupName is not null
*
*GROUP BY
*    a~Material,
*    b~ProductGroup,
*    c~productgrouptext,
*      a~ProductionUnit,
*      a~ActualDeliveredQuantity
*
*INTO TABLE @DATA(it_mat_qty).


*    SELECT
*
*    a~Material,
*        b~productgroup,
*        c~productgrouptext,
*        a~productionunit AS uom,
*        exp~ExternalProductGroupName,
*
*        SUM( a~actualdeliveredquantity ) AS total_del_qty
*
*    FROM i_manufacturingorder AS a
*
*    LEFT JOIN i_product AS b
*        ON b~product = a~material
*
*    LEFT JOIN i_productgrouptext_2 AS c
*        ON c~productgroup = b~productgroup
*       AND c~language     = @sy-langu
*
*      leFT jOIN I_ExtProdGrpText as exp
*      on exp~ExternalProductGroup = b~ExternalProductGroup
*      and exp~ExternalProductGroupName is noT null
*
*    WHERE a~companycode      = @io_companycode
*      AND b~productgroup     IS NOT NULL
*      AND c~productgrouptext IS NOT NULL
*      AND a~actualdeliveredquantity <> 0
*
*    GROUP BY
**    a~Material,
*        b~productgroup,
*        c~productgrouptext,
*        a~productionunit,
*          a~Material,
*         exp~ExternalProductGroupName
*
*    INTO TABLE @DATA(it_mat_qty).

    SELECT

        a~productionunit AS uom,
        exp~externalproductgroupname,
        SUM( a~actualdeliveredquantity ) AS total_del_qty
    FROM i_manufacturingorder AS a

    LEFT JOIN i_product AS b
        ON b~product = a~material

    LEFT JOIN i_productgrouptext_2 AS c
        ON c~productgroup = b~productgroup
       AND c~language     = @sy-langu

    LEFT JOIN i_extprodgrptext AS exp
        ON exp~externalproductgroup = b~externalproductgroup
    WHERE a~companycode      = @io_companycode
      AND b~productgroup     IS NOT NULL
      AND c~productgrouptext IS NOT NULL
      AND a~actualdeliveredquantity <> 0
      AND exp~externalproductgroupname IS NOT NULL
    GROUP BY
        a~productionunit,
        exp~externalproductgroupname
    INTO TABLE @DATA(it_mat_qty).

    DATA lv_factor_mat TYPE p LENGTH 5 DECIMALS 2 VALUE '0.80'.

    LOOP AT it_mat_qty ASSIGNING FIELD-SYMBOL(<fs_mat>).

      IF io_companycode = '1000'
      AND <fs_mat>-uom = 'KG'.

        <fs_mat>-total_del_qty  = <fs_mat>-total_del_qty / 1000.
        <fs_mat>-uom            = 'MT'.

      ELSEIF io_companycode = '2000'
      AND <fs_mat>-uom = 'L'.

        <fs_mat>-total_del_qty  = <fs_mat>-total_del_qty * lv_factor_mat.
        <fs_mat>-uom            = 'KG'.

      ENDIF.

    ENDLOOP.


    SELECT *                                  "#EC CI_ALL_FIELDS_NEEDED
    FROM i_journalentryitem
    WHERE companycode = @io_companycode
    AND  ledger = '0L'
    AND ledgergllineitem = '000001'
    INTO TABLE @DATA(it_last7).


    DATA: lv_curr_month_start  TYPE sy-datum,
          lv_last_month_start  TYPE sy-datum,
          lv_last2_month_start TYPE sy-datum,
          lv_curr_month_end    TYPE sy-datum,
          lv_last_month_end    TYPE sy-datum,
          lv_last2_month_end   TYPE sy-datum.

    DATA: lv_curr_collection  TYPE p DECIMALS 2,
          lv_last_collection  TYPE p DECIMALS 2,
          lv_last2_collection TYPE p DECIMALS 2,
          lv_curr_target      TYPE p DECIMALS 2,
          lv_last_target      TYPE p DECIMALS 2.

    "--- Get Month Dates ---
    lv_curr_month_start = lv_today.
    lv_curr_month_start+6(2) = '01'.

    lv_curr_month_end = lv_curr_month_start + 31.
    lv_curr_month_end+6(2) = '01'.
    lv_curr_month_end = lv_curr_month_end - 1.


    lv_last_month_end = lv_curr_month_start - 1.
    lv_last_month_start = lv_last_month_end.
    lv_last_month_start+6(2) = '01'.

    lv_last2_month_end = lv_last_month_start - 1.
    lv_last2_month_start = lv_last2_month_end.
    lv_last2_month_start+6(2) = '01'.

    "--- Last Month Collection ---
    SELECT SUM( TotalReceiptAmount )
      FROM Z_I_Customersalescollection( P_Language = @sy-langu )
        where postingdate BETWEEN @lv_last_month_start AND @lv_last_month_end
        AND  companycode = @io_companycode
         INTO @lv_last_collection.

    lv_last_collection = abs( lv_last_collection ).

    "--- Last to Last Month (Target for Last Month) ---
*SELECT SUM( amountincompanycodecurrency )
*
*  FROM i_journalentryitem
*  WHERE ledger = '0L'
*    AND FinancialAccountType = 'D'
*    AND ClearingJournalEntry = ''
*    AND postingdate BETWEEN @lv_last2_month_start AND @lv_last2_month_end
*     and  CompanyCode = @io_companycode
*     INTO @lv_last2_collection.
*
*lv_last_target = lv_last2_collection.

*    SELECT SUM( amountincompanycodecurrency )
*      FROM i_journalentryitem
*      WHERE ledger               = '0L'
*        AND financialaccounttype = 'D'
*        AND companycode          = @io_companycode
*
*        " invoices posted in last2 month
*        AND postingdate BETWEEN @lv_last2_month_start
*                            AND @lv_last2_month_end
*
*        " still open OR cleared after last2 month
*        AND (
*               clearingdate IS INITIAL
*            OR clearingdate >= @lv_last_month_start
*            )
*
*      INTO @lv_last_target.


SELECT SUM( NetOverdueAmountP )
  FROM ZI_YFI01_AGE_I02(
         P_KeyDate         = @lv_today,
         P_Interval1InDays = '30',
         P_Interval2InDays = '60',
         P_Interval3InDays = '90',
         P_Interval4InDays = '120',
         P_Interval5InDays = '9999' )
  WHERE companycode  = @io_companycode

    AND postingdate BETWEEN @lv_last2_month_start
                         AND @lv_last2_month_end

    AND (
           clearingdate IS INITIAL
        OR clearingdate >= @lv_last_month_start
        )

  INTO @lv_last_target.

*    SELECT SUM( amountincompanycodecurrency )
*
*      FROM i_journalentryitem
*      WHERE ledger = '0L'
*        AND financialaccounttype = 'D'
*        AND accountingdocumenttype IN ('DZ','AB')
*        AND postingdate BETWEEN @lv_curr_month_start AND @lv_curr_month_end
*         AND  companycode = @io_companycode
*         INTO @lv_curr_collection.

SELECT SUM( TotalReceiptAmount )
  FROM Z_I_Customersalescollection( P_Language = @sy-langu )
  WHERE postingdate BETWEEN @lv_curr_month_start AND @lv_curr_month_end
    AND companycode = @io_companycode
  INTO @lv_curr_collection.


    lv_curr_collection = abs( lv_curr_collection ).


*     SELECT SUM( amountincompanycodecurrency )
*
*  FROM i_journalentryitem
*  WHERE ledger = '0L'
*    AND FinancialAccountType = 'D'
*    AND ClearingJournalEntry = ''
*    AND postingdate   <= @lv_last_month_end
*     and  CompanyCode = @io_companycode
*     INTO @lv_curr_target.

*    SELECT SUM( amountincompanycodecurrency )
*      FROM i_journalentryitem
*      WHERE ledger               = '0L'
*        AND financialaccounttype = 'D'
*        AND companycode          = @io_companycode
*
*        AND postingdate <= @lv_today
*
*        AND (
*               clearingdate IS INITIAL
*            OR clearingdate >= @lv_curr_month_start
*            )
*
*      INTO @lv_curr_target.


SELECT SUM( NetOverdueAmountP )
  FROM ZI_YFI01_AGE_I02(
         P_KeyDate         = @lv_today,
         P_Interval1InDays = '30',
         P_Interval2InDays = '60',
         P_Interval3InDays = '90',
         P_Interval4InDays = '120',
         P_Interval5InDays = '9999' )
  WHERE companycode = @io_companycode
    AND postingdate <= @lv_today
    AND ( clearingdate IS INITIAL OR clearingdate >= @lv_curr_month_start )
  INTO @lv_curr_target.
    "--- Current Month Target = Last Month Collection ---


    DATA: lv_curr_gross TYPE p DECIMALS 2,
          lv_curr_qty   TYPE p DECIMALS 2,
          lv_last_gross TYPE p DECIMALS 2,
          lv_last_qty   TYPE p DECIMALS 2.

    "--- Current Month Dates ---
    lv_curr_month_start = lv_today.
    lv_curr_month_start+6(2) = '01'.

    lv_curr_month_end = lv_curr_month_start + 31.
    lv_curr_month_end+6(2) = '01'.
    lv_curr_month_end = lv_curr_month_end - 1.

    "--- Last Month Dates ---
    lv_last_month_end = lv_curr_month_start - 1.
    lv_last_month_start = lv_last_month_end.
    lv_last_month_start+6(2) = '01'.

    "==========================
    " CURRENT MONTH
    "==========================
    SELECT
      SUM( amt_inr ),
      SUM( billingquantity )

      FROM zi_sales_reg_cube
      WHERE billingdocumenttype = 'CBRE'
        AND billingdocumentdate BETWEEN @lv_curr_month_start AND @lv_curr_month_end
        AND companycode = @io_companycode
         INTO ( @lv_curr_gross, @lv_curr_qty ).

    SELECT
      SUM( amt_inr ),
      SUM( billingquantity )
      FROM zi_sales_reg_cube
      WHERE billingdocumenttype = 'CBRE'
        AND billingdocumentdate BETWEEN @lv_last_month_start AND @lv_last_month_end
         AND companycode = @io_companycode
        INTO ( @lv_last_gross, @lv_last_qty ).




    SELECT SINGLE * FROM
    i_accountingdocumentjournal
    WHERE companycode = @io_companycode
    INTO @DATA(wa_com).

    DATA : header_name TYPE string.

    IF wa_com-companycode = '1000'.
      header_name = 'For MPM PVT. LTD'.
    ELSE.
      header_name = 'MPM Durrans Refracoat Private Limited'.
    ENDIF.

    DATA:
      lv_current  TYPE i_journalentryitem-amountincompanycodecurrency,
      lv_previous TYPE i_journalentryitem-amountincompanycodecurrency,
      lv_change   TYPE i_journalentryitem-amountincompanycodecurrency,
      lv_7days    TYPE sy-datum.


    lv_7days = lv_today - 7.


*    SELECT
*      SUM( AmountInCompanyCodeCurrency )
*    FROM I_JournalEntryItem
*    WHERE Ledger = '0L'
*      AND ClearingJournalEntry = ''
*      AND FinancialAccountType = 'D'
*      AND CompanyCode = @io_companycode
*      AND PostingDate <= @lv_today
*    INTO @lv_current.

    SELECT
        SUM( amountincompanycodecurrency )
      FROM i_journalentryitem
      WHERE ledger                 = '0L'
        AND financialaccounttype   = 'D'
        AND companycode            = @io_companycode

        AND postingdate <= @lv_today
        AND (
               clearingdate IS INITIAL
            OR clearingdate > @lv_today
            )
      INTO @lv_current.


*SELECT
*  SUM( AmountInCompanyCodeCurrency )
*FROM I_JournalEntryItem
*WHERE Ledger = '0L'
*  AND ClearingJournalEntry = ''
*  AND FinancialAccountType = 'D'
*  AND CompanyCode = @io_companycode
*  AND PostingDate <= @lv_7days
*INTO @lv_previous.
    SELECT
        SUM( amountincompanycodecurrency )
      FROM i_journalentryitem
      WHERE ledger               = '0L'
        AND financialaccounttype = 'D'
        AND companycode          = @io_companycode
        AND postingdate <= @lv_7days
        AND (
               clearingdate IS INITIAL
            OR clearingdate > @lv_7days
            )

      INTO @lv_previous.

    lv_change = lv_current - lv_previous.



    lv_first_day = lv_today.
    lv_first_day+6(2) = '01'.

    SELECT
        postingdate,
        grossamount,
        profit
    FROM zi_profit_dashboard
    WHERE postingdate = @lv_today
      AND profit >= 0
    ORDER BY profit DESCENDING
    INTO TABLE @DATA(lt_profit).

    READ TABLE lt_profit INTO DATA(ls_profit) INDEX 1.

    IF sy-subrc = 0.

      DATA(lv_best_date)  = |{ ls_profit-postingdate+6(2) }.{ ls_profit-postingdate+4(2) }.{ ls_profit-postingdate(4) }|.
      DATA(lv_profitamnt)     = ls_profit-profit.
      DATA(lv_gross)      = ls_profit-grossamount.

    ENDIF.



*    SELECT fiscalyear,
*           fiscalmonth,
*           externalproductgroupname,
*           gpr
*      FROM zi_gpr_report(
*           p_exchangeratetype = 'M',
*           p_displaycurrency  = 'INR' )
*           WHERE companycode = @io_companycode
*      INTO TABLE @DATA(lt_gpr_source).



*    SELECT gpr~fiscalyear,
*           gpr~fiscalmonth,
*           gpr~externalproductgroupname,
*           gpr~gpr
*      FROM zi_gpr_report(
*           p_exchangeratetype = 'M',
*           p_displaycurrency  = 'INR' ) AS gpr
*
*      " Inner/Left Join with i_product to enforce the exclusion filter
*      INNER JOIN i_product AS prod
*         ON prod~externalproductgroup = gpr~externalproductgroup "Or join on product/group depending on view keys
*
*      WHERE gpr~companycode = @io_companycode
*        AND prod~externalproductgroup NOT IN ( '2100', '2200', '5000', '5004' )
*
*      INTO TABLE @DATA(lt_gpr_source).
*
*
*    IF lt_gpr_source IS INITIAL.
*      RETURN.
*    ENDIF.
*
*
*    SORT lt_gpr_source BY fiscalyear DESCENDING
*                          fiscalmonth DESCENDING.
*
*    READ TABLE lt_gpr_source INTO DATA(ls_latest) INDEX 1.

    DATA: lv_rep_year  TYPE i,
          lv_rep_month TYPE i.

    lv_rep_year  = lv_today(4).
    lv_rep_month = lv_today+4(2).

*-----------------------------------------------------------------------
* Last 4 Months
*-----------------------------------------------------------------------
    TYPES: BEGIN OF ty_gpr_month,
             seq    TYPE i,
             fiscyr TYPE i,
             fiscmn TYPE n LENGTH 2,
             header TYPE string,
           END OF ty_gpr_month.

    DATA: lt_gpr_months TYPE STANDARD TABLE OF ty_gpr_month,
          ls_gpr_months TYPE ty_gpr_month.

    CLEAR lt_gpr_months.

    DO 4 TIMES.


      IF lv_rep_month < 4.
        EXIT.
      ENDIF.


      CLEAR ls_gpr_months.

      ls_gpr_months-seq    = lines( lt_gpr_months ) + 1.
      ls_gpr_months-fiscyr = lv_rep_year.
      ls_gpr_months-fiscmn = lv_rep_month.

      CASE lv_rep_month.
        WHEN 1.  ls_gpr_months-header = |JAN-{ lv_rep_year }|.
        WHEN 2.  ls_gpr_months-header = |FEB-{ lv_rep_year }|.
        WHEN 3.  ls_gpr_months-header = |MAR-{ lv_rep_year }|.
        WHEN 4.  ls_gpr_months-header = |APR-{ lv_rep_year }|.
        WHEN 5.  ls_gpr_months-header = |MAY-{ lv_rep_year }|.
        WHEN 6.  ls_gpr_months-header = |JUN-{ lv_rep_year }|.
        WHEN 7.  ls_gpr_months-header = |JUL-{ lv_rep_year }|.
        WHEN 8.  ls_gpr_months-header = |AUG-{ lv_rep_year }|.
        WHEN 9.  ls_gpr_months-header = |SEP-{ lv_rep_year }|.
        WHEN 10. ls_gpr_months-header = |OCT-{ lv_rep_year }|.
        WHEN 11. ls_gpr_months-header = |NOV-{ lv_rep_year }|.
        WHEN 12. ls_gpr_months-header = |DEC-{ lv_rep_year }|.
      ENDCASE.

      APPEND ls_gpr_months TO lt_gpr_months.

      lv_rep_month = lv_rep_month - 1.

    ENDDO.

    TYPES: BEGIN OF ty_gpr_4mo_source,
             fiscalyear               TYPE i,
             fiscalmonth              TYPE n LENGTH 2,
             companycode              TYPE bukrs,
             externalproductgroup     TYPE string,
             externalproductgroupname TYPE string,
             gpr                      TYPE p LENGTH 16 DECIMALS 2,
           END OF ty_gpr_4mo_source.

    DATA: lt_gpr_source TYPE TABLE OF ty_gpr_4mo_source,
          ls_gpr_src    TYPE ty_gpr_4mo_source.



    LOOP AT lt_gpr_months INTO DATA(ls_gpr_period).

      DATA: lv_per_first_day TYPE d,
            lv_per_last_day  TYPE d.

      lv_per_first_day(4)   = ls_gpr_period-fiscyr.
      lv_per_first_day+4(2) = ls_gpr_period-fiscmn.
      lv_per_first_day+6(2) = '01'.

      lv_per_last_day = lv_per_first_day + 31.
      lv_per_last_day+6(2) = '01'.
      lv_per_last_day = lv_per_last_day - 1.

      IF ls_gpr_period-fiscyr = lv_today(4)
     AND ls_gpr_period-fiscmn = lv_today+4(2).
        lv_per_last_day = lv_today.
      ENDIF.

      DATA: lt_net_period TYPE TABLE OF ty_summary.
      CLEAR lt_net_period.

      SELECT
          prod~externalproductgroup,
          ext_txt~externalproductgroupname,
          bill~companycode,

         SUM(
      CASE
        WHEN b~billingdocumentdate BETWEEN @lv_per_first_day AND @lv_per_last_day
        THEN b~amt_inr
        ELSE 0
      END ) AS net_month

 FROM zi_sales_reg_cube AS b

      LEFT JOIN i_product AS prod
        ON prod~product = b~material

      LEFT JOIN i_extprodgrptext AS ext_txt
        ON ext_txt~externalproductgroup = prod~externalproductgroup
       AND ext_txt~language            = @sy-langu

      LEFT JOIN i_billingdocument AS bill
        ON bill~billingdocument = b~billingdocument

      WHERE b~companycode             = @io_companycode
        AND b~soldtoparty          NOT IN @lr_excluded_cust
        AND prod~externalproductgroup NOT IN ( '2100', '2200', '5000', '5004' )
        AND b~distributionchannel  IN ( '10', '20' )
        AND b~billingdocumentdate  BETWEEN @lv_per_first_day AND @lv_per_last_day

      GROUP BY
          prod~externalproductgroup,
          ext_txt~externalproductgroupname,
          bill~companycode

      INTO CORRESPONDING FIELDS OF TABLE @lt_net_period.

      DATA: lt_profit_period TYPE TABLE OF ty_profitz.
      CLEAR lt_profit_period.

      SELECT
          externalproductgroup,
          SUM( totalprofitvalue ) AS profitvalue
      FROM z_ysd24_n
      WHERE salesorganization      = @io_companycode
        AND customernumber       NOT IN @lr_excluded_cust
        AND externalproductgroup NOT IN ( '2100', '2200', '5000', '5004' )
        AND distributionchannel  IN ( '10', '20' )
              AND billingdocumenttype NOT IN ( 'L2', 'G2' )
        AND invoicedate BETWEEN @lv_per_first_day AND @lv_per_last_day
      GROUP BY externalproductgroup
      INTO TABLE @lt_profit_period.

      LOOP AT lt_net_period INTO DATA(ls_net_p).

        CLEAR ls_gpr_src.
        ls_gpr_src-fiscalyear               = ls_gpr_period-fiscyr.
        ls_gpr_src-fiscalmonth              = ls_gpr_period-fiscmn.
*        ls_gpr_src-companycode              = ls_net_p-companycode.
        ls_gpr_src-externalproductgroup     = ls_net_p-externalproductgroup.
        ls_gpr_src-externalproductgroupname = ls_net_p-externalproductgroupname.

        READ TABLE lt_profit_period INTO DATA(ls_profit_p)
             WITH KEY externalproductgroup = ls_net_p-externalproductgroup.

        IF sy-subrc = 0 AND ls_net_p-net_month <> 0.
          ls_gpr_src-gpr = ( ls_profit_p-profitvalue / ls_net_p-net_month ) * 100.
        ENDIF.

        APPEND ls_gpr_src TO lt_gpr_source.

      ENDLOOP.

    ENDLOOP.

    IF lt_gpr_source IS INITIAL.
      RETURN.
    ENDIF.
*DATA(lv_gpr_col1) = lt_gpr_months[ 1 ]-header.
*DATA(lv_gpr_col2) = lt_gpr_months[ 2 ]-header.
*DATA(lv_gpr_col3) = lt_gpr_months[ 3 ]-header.
*DATA(lv_gpr_col4) = lt_gpr_months[ 4 ]-header.

    DATA: lv_gpr_col1 TYPE string,
          lv_gpr_col2 TYPE string,
          lv_gpr_col3 TYPE string,
          lv_gpr_col4 TYPE string.


    IF lines( lt_gpr_months ) >= 1.
      lv_gpr_col1 = lt_gpr_months[ 1 ]-header.
    ENDIF.

    IF lines( lt_gpr_months ) >= 2.
      lv_gpr_col2 = lt_gpr_months[ 2 ]-header.
    ENDIF.

    IF lines( lt_gpr_months ) >= 3.
      lv_gpr_col3 = lt_gpr_months[ 3 ]-header.
    ENDIF.

    IF lines( lt_gpr_months ) >= 4.
      lv_gpr_col4 = lt_gpr_months[ 4 ]-header.
    ENDIF.

    TYPES: BEGIN OF ty_gpr_output,
             material_group TYPE string,
             gpr_month1     TYPE p LENGTH 16 DECIMALS 2,
             gpr_month2     TYPE p LENGTH 16 DECIMALS 2,
             gpr_month3     TYPE p LENGTH 16 DECIMALS 2,
             gpr_month4     TYPE p LENGTH 16 DECIMALS 2,
           END OF ty_gpr_output.

    DATA: lt_gpr_output TYPE STANDARD TABLE OF ty_gpr_output,
          ls_gpr_output TYPE ty_gpr_output.


    LOOP AT lt_gpr_source INTO DATA(ls_gpr_source).

      READ TABLE lt_gpr_months INTO DATA(ls_month_match)
           WITH KEY fiscyr = ls_gpr_source-fiscalyear
                    fiscmn = ls_gpr_source-fiscalmonth.

      IF sy-subrc <> 0.
        CONTINUE.
      ENDIF.

      READ TABLE lt_gpr_output INTO ls_gpr_output
           WITH KEY material_group =
                    ls_gpr_source-externalproductgroupname.

      IF sy-subrc <> 0.
        CLEAR ls_gpr_output.
        ls_gpr_output-material_group =
          ls_gpr_source-externalproductgroupname.
      ENDIF.

      CASE ls_month_match-seq.
        WHEN 1.
          ls_gpr_output-gpr_month1 = ls_gpr_source-gpr.
        WHEN 2.
          ls_gpr_output-gpr_month2 = ls_gpr_source-gpr.
        WHEN 3.
          ls_gpr_output-gpr_month3 = ls_gpr_source-gpr.
        WHEN 4.
          ls_gpr_output-gpr_month4 = ls_gpr_source-gpr.
      ENDCASE.

      MODIFY lt_gpr_output FROM ls_gpr_output
        TRANSPORTING gpr_month1
                     gpr_month2
                     gpr_month3
                     gpr_month4
        WHERE material_group = ls_gpr_output-material_group.

      IF sy-subrc <> 0.
        APPEND ls_gpr_output TO lt_gpr_output.
      ENDIF.

    ENDLOOP.

    TYPES: BEGIN OF ty_gpr_source,

             fiscyr                   TYPE i,
             fiscmn                   TYPE n LENGTH 2,

             salesoffice              TYPE vkbur,
             salesofficename          TYPE string,

             externalproductgroup     TYPE string,
             externalproductgroupname TYPE string,

             netamount                TYPE p LENGTH 16 DECIMALS 2,
             cogm                     TYPE p LENGTH 16 DECIMALS 2,
             freight                  TYPE p LENGTH 16 DECIMALS 2,
             gpr                      TYPE p LENGTH 16 DECIMALS 2,

           END OF ty_gpr_source.

    DATA : lt_gpr_source2 TYPE TABLE OF ty_gpr_source,
           ls_gpr_output2 TYPE ty_gpr_source.


    "class
    " Get the oldest month in our window (seq = 4) and newest (seq = 1)
*-----------------------------------------------------------------------
* Fiscal Month Calculation for Sales Office GPR (Apr=1 to Mar=12)
*-----------------------------------------------------------------------
    DATA: lv_so_rep_year   TYPE i,
          lv_so_rep_month  TYPE i,
          lv_so_fisc_year  TYPE i,
          lv_so_fisc_month TYPE i.

    lv_so_rep_year  = lv_today(4).
    lv_so_rep_month = lv_today+4(2).

    lv_so_fisc_month = COND i(
      WHEN lv_so_rep_month >= 4 THEN lv_so_rep_month - 3
      ELSE                           lv_so_rep_month + 9
    ).

    lv_so_fisc_year = COND i(
      WHEN lv_so_rep_month >= 4 THEN lv_so_rep_year
      ELSE                           lv_so_rep_year - 1
    ).

*-----------------------------------------------------------------------
* Build Last 4 Fiscal Months for Sales Office
*-----------------------------------------------------------------------
    TYPES: BEGIN OF ty_so_month,
             seq    TYPE i,
             fiscyr TYPE i,
             fiscmn TYPE n LENGTH 2,
             header TYPE string,
           END OF ty_so_month.

    DATA: lt_so_months TYPE STANDARD TABLE OF ty_so_month,
          ls_so_months TYPE ty_so_month.

    CLEAR lt_so_months.

    DO 4 TIMES.

      " STOP if fiscal month goes below 1 (crossed into previous fiscal year)
      IF lv_so_fisc_month < 1.
        EXIT.
      ENDIF.

      CLEAR ls_so_months.

      ls_so_months-seq = lines( lt_so_months ) + 1.

      DATA(lv_so_cal_month) = COND i(
        WHEN lv_so_fisc_month <= 9 THEN lv_so_fisc_month + 3
        ELSE                            lv_so_fisc_month - 9
      ).

      DATA(lv_so_cal_year) = COND i(
        WHEN lv_so_fisc_month <= 9 THEN lv_so_fisc_year
        ELSE                            lv_so_fisc_year + 1
      ).

      ls_so_months-fiscyr = lv_so_cal_year.
      ls_so_months-fiscmn = lv_so_cal_month.

      CASE lv_so_cal_month.
        WHEN 1.  ls_so_months-header = |JAN-{ lv_so_cal_year }|.
        WHEN 2.  ls_so_months-header = |FEB-{ lv_so_cal_year }|.
        WHEN 3.  ls_so_months-header = |MAR-{ lv_so_cal_year }|.
        WHEN 4.  ls_so_months-header = |APR-{ lv_so_cal_year }|.
        WHEN 5.  ls_so_months-header = |MAY-{ lv_so_cal_year }|.
        WHEN 6.  ls_so_months-header = |JUN-{ lv_so_cal_year }|.
        WHEN 7.  ls_so_months-header = |JUL-{ lv_so_cal_year }|.
        WHEN 8.  ls_so_months-header = |AUG-{ lv_so_cal_year }|.
        WHEN 9.  ls_so_months-header = |SEP-{ lv_so_cal_year }|.
        WHEN 10. ls_so_months-header = |OCT-{ lv_so_cal_year }|.
        WHEN 11. ls_so_months-header = |NOV-{ lv_so_cal_year }|.
        WHEN 12. ls_so_months-header = |DEC-{ lv_so_cal_year }|.
      ENDCASE.

      APPEND ls_so_months TO lt_so_months.

      lv_so_fisc_month = lv_so_fisc_month - 1.
      " NO wrap here — EXIT when boundary crossed

    ENDDO.

    DATA: lv_so_col1 TYPE string,
          lv_so_col2 TYPE string,
          lv_so_col3 TYPE string,
          lv_so_col4 TYPE string.

    IF lines( lt_so_months ) >= 1. lv_so_col1 = lt_so_months[ 1 ]-header. ENDIF.
    IF lines( lt_so_months ) >= 2. lv_so_col2 = lt_so_months[ 2 ]-header. ENDIF.
    IF lines( lt_so_months ) >= 3. lv_so_col3 = lt_so_months[ 3 ]-header. ENDIF.
    IF lines( lt_so_months ) >= 4. lv_so_col4 = lt_so_months[ 4 ]-header. ENDIF.

*-----------------------------------------------------------------------
* Build From/To Date
*-----------------------------------------------------------------------
    DATA: lv_so_from_date TYPE d,
          lv_so_to_date   TYPE d.

    READ TABLE lt_so_months INTO DATA(ls_so_oldest)
         WITH KEY seq = lines( lt_so_months ).

    IF sy-subrc = 0.
      lv_so_from_date(4)   = ls_so_oldest-fiscyr.
      lv_so_from_date+4(2) = ls_so_oldest-fiscmn.
      lv_so_from_date+6(2) = '01'.
    ENDIF.

    lv_so_to_date = lv_today.

*-----------------------------------------------------------------------
* SELECT Sales Data
*-----------------------------------------------------------------------
*SELECT
*    cal~calendaryear  AS fiscyr,
*    cal~calendarmonth AS fiscmn,
*    csa~salesoffice,
*    sot~salesofficename,
*    prod~externalproductgroup,
*    ext~externalproductgroupname,
*    SUM( b~netamountindisplaycurrency ) AS netamount
*
*FROM i_billingdocumentitemcube(
*       p_exchangeratetype = 'M',
*       p_displaycurrency  = 'INR'
*     ) AS b
*
*INNER JOIN i_calendardate AS cal
*  ON cal~calendardate = b~billingdocumentdate
*
*INNER JOIN i_product AS prod
*  ON prod~product = b~product
*
*LEFT JOIN i_customersalesarea AS csa
*  ON csa~customer = b~soldtoparty
*
*LEFT JOIN i_extprodgrptext AS ext
*  ON ext~externalproductgroup = prod~externalproductgroup
* AND ext~language = @sy-langu
*
*LEFT JOIN i_salesofficetext AS sot
*  ON sot~salesoffice = csa~salesoffice
* AND sot~language    = @sy-langu
*
*WHERE b~companycode  = @io_companycode
*  AND b~soldtoparty NOT IN @lr_excluded_cust
*  AND prod~externalproductgroup NOT IN ( '2100', '2200', '5000', '5004' )
*  AND b~billingdocumentdate BETWEEN @lv_so_from_date AND @lv_so_to_date
*
*GROUP BY
*    cal~calendaryear,
*    cal~calendarmonth,
*    csa~salesoffice,
*    sot~salesofficename,
*    prod~externalproductgroup,
*    ext~externalproductgroupname
*
*INTO TABLE @DATA(lt_so_sales).


    SELECT
        cal~calendaryear  AS fiscyr,
        cal~calendarmonth AS fiscmn,
        csa~salesoffice,
        sot~salesofficename,
        prod~externalproductgroup,
        ext~externalproductgroupname,

SUM(
      CASE
        WHEN b~billingdocumentdate BETWEEN @lv_so_from_date AND @lv_so_to_date
        THEN b~netamount
        ELSE 0
      END ) AS netamount

 FROM zi_sales_reg_cube AS b

    INNER JOIN i_calendardate AS cal
      ON cal~calendardate = b~billingdocumentdate

    INNER JOIN i_product AS prod
      ON prod~product = b~material


    LEFT JOIN i_customersalesarea AS csa
      ON csa~customer = b~soldtoparty
       AND csa~salesorganization   = b~salesorganization

    LEFT JOIN i_extprodgrptext AS ext
      ON ext~externalproductgroup = prod~externalproductgroup
     AND ext~language = @sy-langu

    LEFT JOIN i_salesofficetext AS sot
      ON sot~salesoffice = csa~salesoffice
     AND sot~language    = @sy-langu

    WHERE b~companycode  = @io_companycode
      AND b~soldtoparty NOT IN @lr_excluded_cust
      AND prod~externalproductgroup NOT IN ( '2100', '2200', '5000', '5004' )
      AND b~billingdocumentdate BETWEEN @lv_so_from_date AND @lv_so_to_date
      AND b~distributionchannel IN ( '10', '20', '30' )

    GROUP BY
        cal~calendaryear,
        cal~calendarmonth,
        csa~salesoffice,
        sot~salesofficename,
        prod~externalproductgroup,
        ext~externalproductgroupname

    INTO TABLE @DATA(lt_so_sales).


    SELECT
        cal~calendaryear  AS fiscyr,
        cal~calendarmonth AS fiscmn,
        csa~salesoffice,
        prod~externalproductgroup,
        SUM( z~cogm )    AS cogm,
        SUM( z~freight ) AS freight

    FROM zcogm AS z

    INNER JOIN i_billingdocumentitemcube(
           p_exchangeratetype = 'M',
           p_displaycurrency  = 'INR'
         ) AS b
      ON z~billingdocument = b~billingdocument

    INNER JOIN i_calendardate AS cal
      ON cal~calendardate = b~billingdocumentdate

    INNER JOIN i_product AS prod
      ON prod~product = b~product

    LEFT JOIN i_customersalesarea AS csa
      ON csa~customer = b~soldtoparty

    WHERE b~companycode  = @io_companycode
      AND b~soldtoparty NOT IN @lr_excluded_cust
      AND b~billingdocumentdate BETWEEN @lv_so_from_date AND @lv_so_to_date

    GROUP BY
        cal~calendaryear,
        cal~calendarmonth,
        csa~salesoffice,
        prod~externalproductgroup

    INTO TABLE @DATA(lt_so_cogm).

*-----------------------------------------------------------------------
* Calculate GPR and Build lt_so_gpr_source
*-----------------------------------------------------------------------
*-----------------------------------------------------------------------
* Profit per Sales Office / Product Group / Period (from Z_YSD24_N)
*-----------------------------------------------------------------------
    TYPES: BEGIN OF ty_so_profit,
             fiscyr               TYPE i_calendardate-calendaryear,
             fiscmn               TYPE i_calendardate-calendarmonth,
             salesoffice          TYPE vkbur,
             externalproductgroup TYPE string,
             profitvalue          TYPE p LENGTH 16 DECIMALS 2,
           END OF ty_so_profit.

    DATA: lt_so_profit TYPE TABLE OF ty_so_profit.

    SELECT
        cal~calendaryear  AS fiscyr,
        cal~calendarmonth AS fiscmn,
        csa~salesoffice,
        y~externalproductgroup,
        SUM( y~totalprofitvalue ) AS profitvalue

    FROM z_ysd24_n AS y

    INNER JOIN i_calendardate AS cal
      ON cal~calendardate = y~invoicedate

    LEFT JOIN i_customersalesarea AS csa
      ON csa~customer = y~customernumber

    WHERE y~salesorganization = @io_companycode
      AND y~customernumber  NOT IN @lr_excluded_cust
      AND y~externalproductgroup NOT IN ( '2100', '2200', '5000', '5004' )
      AND y~distributionchannel IN ( '10', '20', '30' )
      AND y~invoicedate BETWEEN @lv_so_from_date AND @lv_so_to_date

    GROUP BY
        cal~calendaryear,
        cal~calendarmonth,
        csa~salesoffice,
        y~externalproductgroup

    INTO TABLE @lt_so_profit.


    TYPES: BEGIN OF ty_so_gpr_source,
             fiscyr                   TYPE i,
             fiscmn                   TYPE n LENGTH 2,
             salesoffice              TYPE vkbur,
             salesofficename          TYPE string,
             externalproductgroup     TYPE string,
             externalproductgroupname TYPE string,
             netamount                TYPE p LENGTH 16 DECIMALS 2,
             cogm                     TYPE p LENGTH 16 DECIMALS 2,
             freight                  TYPE p LENGTH 16 DECIMALS 2,
             gpr                      TYPE p LENGTH 16 DECIMALS 2,
             profit                   TYPE p LENGTH 16 DECIMALS 2,
           END OF ty_so_gpr_source.

    DATA: lt_so_gpr_source TYPE TABLE OF ty_so_gpr_source,
          ls_so_gpr_output TYPE ty_so_gpr_source.

    DATA: lv_so_profit TYPE p LENGTH 16 DECIMALS 2,
          lv_so_gpr    TYPE p LENGTH 16 DECIMALS 2.


    LOOP AT lt_so_sales INTO DATA(ls_so_sale).

      CLEAR lv_so_profit.
      lv_so_gpr = 0.

      READ TABLE lt_so_profit INTO DATA(ls_so_profit)
           WITH KEY salesoffice          = ls_so_sale-salesoffice
                    externalproductgroup = ls_so_sale-externalproductgroup
                    fiscyr               = ls_so_sale-fiscyr
                    fiscmn               = ls_so_sale-fiscmn.

      IF sy-subrc = 0.
        lv_so_profit = ls_so_profit-profitvalue.

        IF ls_so_sale-netamount <> 0.
          lv_so_gpr = ( lv_so_profit / ls_so_sale-netamount ) * 100.
        ENDIF.
      ENDIF.

      CLEAR ls_so_gpr_output.
      ls_so_gpr_output-fiscyr                   = ls_so_sale-fiscyr.
      ls_so_gpr_output-fiscmn                   = ls_so_sale-fiscmn.
      ls_so_gpr_output-salesoffice              = ls_so_sale-salesoffice.
      ls_so_gpr_output-salesofficename          = ls_so_sale-salesofficename.
      ls_so_gpr_output-externalproductgroup     = CONV string( ls_so_sale-externalproductgroup ).
      ls_so_gpr_output-externalproductgroupname = CONV string( ls_so_sale-externalproductgroupname ).
      ls_so_gpr_output-netamount                = ls_so_sale-netamount.
      ls_so_gpr_output-profit                   = lv_so_profit.
      ls_so_gpr_output-gpr                      = lv_so_gpr.

      APPEND ls_so_gpr_output TO lt_so_gpr_source.

    ENDLOOP.


    DATA: lv_first_days TYPE datum.

    lv_first_days = lv_today.
    lv_first_day+6(2) = '01'.

    TYPES: BEGIN OF ty_profit,
             companycode TYPE bukrs,
             gross       TYPE p LENGTH 16 DECIMALS 2,
             cogs47      TYPE p LENGTH 16 DECIMALS 2,
             freight     TYPE p LENGTH 16 DECIMALS 2,
           END OF ty_profit.

    DATA: lt_profits TYPE TABLE OF ty_profit.


    SELECT
        g~companycode,

        SUM( g~grossamount )     AS gross,
        SUM( c~amount )          AS cogs47,
        SUM( f~freightamount )   AS freight

    FROM zi_gross_daywise AS g

    LEFT OUTER JOIN zi_47_daywise AS c
      ON c~postingdate = g~postingdate
     AND c~companycode = g~companycode

    LEFT OUTER JOIN zi_freight_daywise AS f
      ON f~billingdocumentdate = g~postingdate
     AND f~companycode         = g~companycode

    WHERE g~postingdate BETWEEN @lv_first_days AND @lv_today

    GROUP BY
        g~companycode

    INTO TABLE @lt_profits.


    TYPES: BEGIN OF ty_daywise,
             postingdate TYPE datum,
             companycode TYPE bukrs,
             gross       TYPE p LENGTH 16 DECIMALS 2,
             cogs47      TYPE p LENGTH 16 DECIMALS 2,
             freight     TYPE p LENGTH 16 DECIMALS 2,
           END OF ty_daywise.

    DATA lt_daywise TYPE TABLE OF ty_daywise.


    SELECT
        g~postingdate,
        g~companycode,

        SUM( g~grossamount )   AS gross,
        SUM( c~amount )        AS cogs47,
        SUM( f~freightamount ) AS freight

    FROM zi_gross_daywise AS g

    LEFT OUTER JOIN zi_47_daywise AS c
      ON c~postingdate = g~postingdate
     AND c~companycode = g~companycode

    LEFT OUTER JOIN zi_freight_daywise AS f
      ON f~billingdocumentdate = g~postingdate
     AND f~companycode         = g~companycode

    WHERE g~postingdate BETWEEN @lv_first_day AND @lv_today
    AND g~companycode = @io_companycode

    GROUP BY
        g~postingdate,
        g~companycode

    INTO TABLE @lt_daywise.
    DATA:
      lv_fiscyear   TYPE gjahr,
      lv_fiscperiod TYPE poper.


    SELECT SINGLE
           fiscalyear,
           fiscalperiod
    FROM i_fiscalcalendardate
    WHERE calendardate      = @lv_today
      AND fiscalyearvariant = 'V3'
    INTO (@lv_fiscyear,
          @lv_fiscperiod).


    DATA lv_local_amount TYPE p LENGTH 16 DECIMALS 2.

    SELECT SINGLE
           SUM( amountinloacalcurr )
    FROM zi_2123_user_dev_c
    WHERE companycode  = @io_companycode
      AND fiscayear    = @lv_fiscyear
      AND fiscalperiod = @lv_fiscperiod
    INTO @lv_local_amount.

    DATA : lv_tempprof  TYPE p LENGTH 16 DECIMALS 2,
           lv_tempgross TYPE p LENGTH 16 DECIMALS 2,
           lv_temploss  TYPE p LENGTH 16 DECIMALS 2,
           lv_tempcogm  TYPE p LENGTH 16 DECIMALS 2,
           lv_tempfrg   TYPE p LENGTH 16 DECIMALS 2.

    DATA : lv_bedate  TYPE string,
           lv_bevalue TYPE  p LENGTH 16 DECIMALS 2.

    SORT lt_daywise BY postingdate ASCENDING.

    LOOP AT lt_daywise INTO DATA(wa_daywise).
      lv_tempgross = lv_tempgross +  ( wa_daywise-gross * -1 ) .
      lv_tempcogm = lv_tempcogm + wa_daywise-cogs47.
      lv_tempfrg = lv_tempfrg + wa_daywise-freight.

      lv_tempprof = lv_tempgross - lv_tempcogm - lv_tempfrg - lv_local_amount .

      IF lv_tempprof > 0.

        lv_bedate = |{ wa_daywise-postingdate+6(2) }.{ wa_daywise-postingdate+4(2) }.{ wa_daywise-postingdate(4) }|.
*        lv_bevalue = lv_tempgross.
        lv_bevalue = lv_tempgross.
        EXIT.
      ENDIF.

      CLEAR wa_daywise.
    ENDLOOP.


    "mat vs achv


    DATA lv_curr_month TYPE n LENGTH 2.
    lv_curr_month = lv_today+4(2).


    DATA lv_month_int TYPE i.
    lv_month_int = lv_curr_month.

    DATA lr_prod_name TYPE RANGE OF string.

    LOOP AT it_product_summary INTO DATA(ls_ps_temp).
      IF ls_ps_temp-externalproductgroupname IS NOT INITIAL.
        APPEND VALUE #(
          sign   = 'I'
          option = 'EQ'
          low    = ls_ps_temp-externalproductgroupname
        ) TO lr_prod_name.
      ENDIF.
    ENDLOOP.

    SORT lr_prod_name BY low.
    DELETE ADJACENT DUPLICATES FROM lr_prod_name COMPARING low.

    TYPES: BEGIN OF ty_bva,
             prod_name           TYPE string,
             projection_in_qty   TYPE p LENGTH 15 DECIMALS 3,
             schedule_qty        TYPE p LENGTH 13 DECIMALS 3,
             actual_qty          TYPE p LENGTH 13 DECIMALS 3,
             billingquantityunit TYPE string,
           END OF ty_bva.

    DATA lt_bva TYPE TABLE OF ty_bva.

    IF lr_prod_name IS NOT INITIAL.

      SELECT
          prod_name,
          SUM( projection_in_qty ) AS projection_in_qty,
          SUM( schedule_qty )      AS schedule_qty,
          SUM( actual_qty )        AS actual_qty,
          billingquantityunit
        FROM zc_budgetvsactual
        WHERE month_in_no = @lv_month_int
          AND prod_name   IN @lr_prod_name
        GROUP BY
          prod_name,
          billingquantityunit
        INTO CORRESPONDING FIELDS OF TABLE @lt_bva.

    ENDIF.



    DATA(lv_header) =
    |<form1>| &&
    |<Design>| &&
    |<Subform7>| &&
    |<headertext>{ header_name }</headertext> | &&
    |<fromdat>{ lv_first_txt }</fromdat>| &&
    |<todate>{ lv_today_txt }</todate>| &&
    |</Subform7>| &&
    |<amnt3>{ lv_fiscal_average }</amnt3>| &&      "lv_fiscal_avg
    |<amnt2>{ lv_fiscal_lowest }</amnt2>| &&       "lv_lowest_amt
    |<amnt1>{ lv_without_freight }</amnt1>| &&           "lv_total
    |<Subform3>| &&
    |<prbevalue>{ lv_bel_fy }</prbevalue>| &&
    |<bevalue2></bevalue2>| &&
    |<beval1>{ lv_beal1 }</beval1>| &&
    |<beval2>{ lv_bel }</beval2>| &&
    |<prbevalue>{ lv_bel_fy }</prbevalue>| &&
    |<bevalue2></bevalue2>| &&
    |</Subform3>| &&
    |<Subform4>| &&
    |<curs>{ lv_bel }</curs>| &&
    |<TextField></TextField>| &&
    |<sal1>5</sal1>| &&
    |<sal2>{ lv_bel }</sal2>| &&
    |<TextField></TextField>| &&
    |<sal3>10</sal3>| &&
    |<sal4>{ lv_bel }</sal4>| &&
    |<TextField></TextField>| &&
    |<targetprof>{ lv_bel }</targetprof>| &&
    |<curavg>{ lv_curavg_day }</curavg>| &&
    |<slae1vg>{ lv_total_5 }</slae1vg>| &&
    |<sale2avg>{ lv_total_10 }</sale2avg>| &&
    |<tfavg>{ lv_beal1_day }</tfavg>| &&
    |<curtar>N/A</curtar>| &&
    |<sale1tar>{ lv_final_value }</sale1tar>| &&
    |<sale2tar>{ lv_final_value_10 }</sale2tar>| &&
    |<tftar>{ lv_final_beal1 }</tftar>| &&
    |<curtotals>{ lv_gross_days }</curtotals>| &&
    |<sale2total>{ lv_5_days }</sale2total>| &&
    |<sale2toatl>{ lv_10_days }</sale2toatl>| &&
    |<tftoatl>{ lv_beal1 }</tftoatl>| &&
    |<currproflos>{ currprofloss }</currproflos>| &&
    |<sale1prof>{ sale1prof }</sale1prof>| &&
    |<sale2prof>{ sale2prof }</sale2prof>| &&
    |<tfprofloss></tfprofloss>| &&
    |</Subform4>| &&
    |<Subform5>| &&
    |<sale2avg>{ lv_bevalue }</sale2avg>| &&   "lv_profitamnt
    |<dateofbreakeven> { lv_bedate }</dateofbreakeven>| && "lv_best_date
    |<GrossSaleValueofBreakEven></GrossSaleValueofBreakEven>| &&  "lv_gross
    |<BasicSaleValueofBreakEven></BasicSaleValueofBreakEven>| &&
    |</Subform5>| &&
    |<Subform4>| &&
    |<curs></curs>| &&
    |<TextField></TextField>| &&
    |<TextField></TextField>| &&
    |<prevbas>{ lv_gross_last_month }</prevbas>| &&
    |<currsal>{ lv_gross_total }</currsal>| &&
    |<chansal>{ lv_gross_diff }</chansal>| &&
    |<prevloss>{ lv_prev_loss }</prevloss>| &&
    |<currloss>{ lv_loss }</currloss>| &&
    |<changloss>{ lv_loss_diff }</changloss>| &&
    |<prevprof>{ lv_prev_profit }</prevprof>| &&
    |<currprof>{ lv_profit }</currprof>| &&
    |<chanprof>{ lv_pro_diff }</chanprof>| &&
    |</Subform4>| &&

    |<Subform4>| &&
    |<curs></curs>| &&
    |<TextField></TextField>| &&
    |<TextField></TextField>| &&
    |<grossval>{ lv_gross_total }</grossval>| &&
    |<cogsfre>{  lv_46frg  }</cogsfre>| &&
    |</Subform4>| &&

    |<Subform6>| &&
    |<DaySale>{ lv_total_36 }</DaySale>| &&
    |<Avg.SaleCurent>{ lv_curavg_day }</Avg.SaleCurent>| &&
    |<curmEBDIT>{ lv_result }</curmEBDIT>| &&
    |<currmonfree>{ currmonthebit }</currmonfree>| &&
    |</Subform6>| &&

    |</Design>| &&

    |<grwisesales>| &&
    |<Table1>| &&
    |<HeaderRow/>| &&
    |<Row1/>| .

    DATA lv_gr_xml TYPE string.

    LOOP AT it_product_summary INTO DATA(ls_prod).

      IF ls_prod-net_month = 0.
        CONTINUE.
      ENDIF.
      DATA(lv_gr_row) =                                 "#EC CI_NOORDER
      |<Row2>| &&
      |<matgrp>{ me->escape_xml( ls_prod-externalproductgroupname ) }</matgrp>| &&
      |<dayqty>{ ls_prod-qty_today }</dayqty>| &&
      |<totalqty>{ ls_prod-qty_month }</totalqty>| &&
      |<uom>{ ls_prod-billingquantityunit }</uom>| &&
      |<netvalue>{ ls_prod-net_month }</netvalue>| &&
      |<gpr>{ ls_prod-gpr }</gpr>| &&
      |</Row2>| .

      CONCATENATE lv_gr_xml lv_gr_row INTO lv_gr_xml.
    ENDLOOP.

    DATA lv_exp_xml TYPE string.


    DATA(lv_footer1) =
    |</Table1>| &&
    |</grwisesales>| &&

    |<export>| &&
    |<Table1>| &&
    |<HeaderRow/>| &&
    |<Row1/>| .

    LOOP AT it_export INTO DATA(ls_expp).

      IF ls_expp-net_month = 0.
        CONTINUE.
      ENDIF.

      DATA(lv_exp_row) =
            |<Row2>| &&
            |<matgrp1>{  me->escape_xml( ls_expp-externalproductgroupname ) }</matgrp1>| &&
            |<dayqty>{ ls_expp-qty_today }</dayqty>| &&
            |<totalqty>{ ls_expp-qty_month }</totalqty>| &&
            |<uom>{ ls_expp-billingquantityunit }</uom>| &&
            |<netvalue>{ ls_expp-net_month }</netvalue>| &&
            |<gpr>{ ls_expp-gpr }</gpr>| &&
            |</Row2>| .
      CONCATENATE lv_exp_xml lv_exp_row INTO lv_exp_xml.

    ENDLOOP.

    DATA lv_holca_xml TYPE string.

    DATA(lv_footer2) =
    |</Table1>| &&
    |</export>| &&

    |<holca>| &&
    |<Table1>| &&
    |<HeaderRow/>| &&
    |<Row1/>| .

    IF it_holca IS INITIAL.

      lv_holca_xml =
      |<Row2>| &&
      |<matgrp2></matgrp2>| &&
      |<dayqty>0</dayqty>| &&
      |<totalqty>0</totalqty>| &&
      |<uom></uom>| &&
      |<netvalue>0</netvalue>| &&
      |<gpr></gpr>| &&
      |</Row2>|.

    ELSE.

      LOOP AT it_holca INTO DATA(ls_holcda).


        IF ls_holcda-net_month = 0.
          CONTINUE.
        ENDIF.

        DATA(lv_hol_row) =
       |<Row2>| &&
       |<matgrp2>{ me->escape_xml( ls_holcda-externalproductgroupname ) }</matgrp2>| &&
       |<dayqty>{ CONV string( ls_holcda-qty_today ) }</dayqty>| &&
       |<totalqty>{ CONV string( ls_holcda-qty_month ) }</totalqty>| &&
       |<uom>{ ls_holcda-billingquantityunit }</uom>| &&
       |<netvalue>{ CONV string( ls_holcda-net_month ) }</netvalue>| &&
       |<gpr>{ ls_holcda-gpr }</gpr>| &&
       |</Row2>|.
        CONCATENATE lv_holca_xml lv_hol_row INTO lv_holca_xml.

      ENDLOOP.

    ENDIF.

    DATA lv_cheeyar_xml TYPE string.


    DATA(lv_footer3) =
    |</Table1>| &&
    |</holca>| &&

    |<cheyyar>| &&
    |<Table1>| &&
    |<HeaderRow/>| &&
    |<Row1/>| .

    LOOP AT it_cheeyar INTO DATA(ls_chyyr).

      IF ls_chyyr-net_month = 0.
        CONTINUE.
      ENDIF.

      DATA(lv_chy_row) =
    |<Row2>| &&
    |<matgrp3>{ me->escape_xml( ls_chyyr-externalproductgroupname )  }</matgrp3>| &&
    |<dayqty>{ ls_chyyr-qty_today }</dayqty>| &&
    |<totalqty>{ ls_chyyr-qty_month  }</totalqty>| &&
    |<uom>{ ls_chyyr-billingquantityunit }</uom>| &&
    |<netvalue>{ ls_chyyr-net_month }</netvalue>| &&
    |<gpr>{ ls_chyyr-gpr }</gpr>| &&
    |</Row2>| .
      CONCATENATE lv_cheeyar_xml lv_chy_row INTO lv_cheeyar_xml.

    ENDLOOP.


    DATA(lv_footer4) =
    |</Table1>| &&
    |</cheyyar>| &&
    |<Subform8>| &&
    |<amdnexpcurr>{ lv_value_all }</amdnexpcurr>| &&
    |<admifiscal>{ lv_lowest_amt_all }</admifiscal>| &&
    |<fiscal>{ lv_lowest_amt_028 }</fiscal>| &&
    |<manffis>{ lv_lowest_amt_020 }</manffis>| &&
    |<sellfis>{ lv_lowest_amt_029 }</sellfis>| &&
    |<admifiscavg>{ lv_fiscal_avg_all }</admifiscavg>| &&
    |<fiscalavg>{ lv_fiscal_avg_028 }</fiscalavg>| &&
    |<fiscal2>{ lv_fiscal_avg_020 }</fiscal2>| &&
    |<fiscal3>{ lv_fiscal_avg_029 }</fiscal3>| &&
    |<admincurr>{ lv_value_028 }</admincurr>| &&
    |<manfcurr>{ lv_value_020 }</manfcurr>| &&
    |<sellcurrf>{ lv_selling_value }</sellcurrf>| &&
    |</Subform8>| &&

    |<Table2>| &&
    |<HeaderRow/>| &&
    |<Row1/>| &&
    |<Row2/>| &&
    |<Row3>| &&
    |<target>{ lv_curr_target }</target>| &&
    |<collection>{ lv_curr_collection }</collection>| &&
    |<target1>{ lv_last_target }</target1>| &&
    |<collection1>{ lv_last_collection }</collection1>| &&
    |</Row3>| &&
    |</Table2>| &&

    |<Table2>| &&
    |<HeaderRow/>| &&
    |<Row1/>| &&
    |<Row2/>| &&
    |<Row3>| &&
    |<exptarget></exptarget>| &&
    |<expcoellction></expcoellction>| &&
    |<targecollexp></targecollexp>| &&
    |<exptargt></exptargt>| &&
    |</Row3>| &&
    |</Table2>| &&

    |<Table2>| &&
    |<HeaderRow/>| &&
    |<Row1/>| &&
    |<Row2/>| &&
    |<Row3>| &&
    |<salesgross>{ lv_curr_gross }</salesgross>| &&
    |<salesqun>{ lv_curr_qty }</salesqun>| &&
    |<saleslasgross>{ lv_last_gross }</saleslasgross>| &&
    |<saleslasquan>{ lv_last_qty }</saleslasquan>| &&
    |</Row3>| &&
    |</Table2>| &&

    |<Table2>| &&
    |<HeaderRow/>| &&
    |<Row1/>| &&
    |<Row3>| &&
    |<detncufrr></detncufrr>| &&
    |<lastmonth></lastmonth>| &&
    |</Row3>| &&
    |</Table2>| &&

    |<Table3>| &&
    |<HeaderRow/>| &&
    |<Row1>| &&
    |<month1>{ a }</month1>| &&
    |<month2>{ b }</month2>| &&
    |<month3>{ c }</month3>| &&
    |</Row1>| &&

    |<Row2>| &&
    |<mar1>{ lv_mar_7 }</mar1>| &&
    |<feb1>{ lv_feb_7 }</feb1>| &&
    |<jan1>{ lv_jan_7 }</jan1>| &&
    |</Row2>| &&

    |<Row3>| &&
    |<mar2>{ lv_mar_03 }</mar2>| &&
    |<feb2>{ lv_feb_03 }</feb2>| &&
    |<jan2>{ lv_jan_03 }</jan2>| &&
    |</Row3>| &&

    |<Row4>| &&
    |<mar3>{ lv_mar_71 }</mar3>| &&
    |<feb3>{ lv_feb_71 }</feb3>| &&
    |<jan3>{ lv_jan_71 }</jan3>| &&
    |</Row4>| &&

    |<Row5>| &&
    |<mar4>{ lv_mar_13 }</mar4>| &&
    |<feb4>{ lv_feb_13 }</feb4>| &&
    |<kan4>{ lv_jan_13 }</kan4>| &&
    |</Row5>| &&

    |</Table3>| &&

    |<lastfourmonth>| &&
    |<Table4>| &&
    |<HeaderRow/>| &&
    |<Row1>| &&
    |<mon1>{ lv_gpr_col1 }</mon1>| &&
    |<mon2>{ lv_gpr_col2 }</mon2>| &&
    |<mon3>{ lv_gpr_col3 }</mon3>| &&
    |<mon4>{ lv_gpr_col4 }</mon4>| &&
    |</Row1>| .

    DATA lv_grp_lm TYPE string.



    LOOP AT lt_gpr_output INTO DATA(ls_gprlast).

      DATA(lv_lm_row) =
        |<Row2>| &&
        |<MaterialGroup>{ ls_gprlast-material_group }</MaterialGroup>| &&
        |<mon1de>{ ls_gprlast-gpr_month1 }</mon1de>| &&
        |<mon2de>{ ls_gprlast-gpr_month2 }</mon2de>| &&
        |<mon3de>{ ls_gprlast-gpr_month3 }</mon3de>| &&
        |<mon4de>{ ls_gprlast-gpr_month4 }</mon4de>| &&
        |</Row2>| .

      CONCATENATE lv_grp_lm lv_lm_row INTO lv_grp_lm.

    ENDLOOP.


    DATA(lv_footer5) =
       |</Table4>| &&
       |</lastfourmonth>| &&

       |<materialprodgrpwise>| &&
       |<Table5>| &&
       |<HeaderRow/>| .

    DATA lv_grp_wise TYPE string.


    LOOP AT it_mat_qty INTO DATA(ls_mat).

      DATA(lv_mat_row) =                                "#EC CI_NOORDER
   |<Row1>| &&
   |<Cell1>{ ls_mat-externalproductgroupname }</Cell1>| &&
   |<Cell2>{ ls_mat-total_del_qty }</Cell2>| &&
   |<Cell3>{ ls_mat-uom }</Cell3>| &&
*|<Cell4></Cell4>| &&
*|<Cell5></Cell5>| &&
*|<Cell6></Cell6>| &&
   |</Row1>| .

      CONCATENATE lv_grp_wise lv_mat_row INTO lv_grp_wise.
    ENDLOOP.




    DATA(lv_footer6) =
    |</Table5>| &&
    |</materialprodgrpwise>| &&

    |<inventoryadjust>| &&
    |<Table7>| &&
    |<HeaderRow/>| &&
    |<Row1/>| &&
    |<Row2>| &&
    |<materialgrp></materialgrp>| &&
    |<quan></quan>| &&
    |<uom></uom>| &&
    |<amount></amount>| &&
    |<mtrialgrp2></mtrialgrp2>| &&
    |<quan2></quan2>| &&
    |<uom2></uom2>| &&
    |<amnt2></amnt2>| &&
    |</Row2>| &&
    |</Table7>| &&
    |</inventoryadjust>| &&

    |<scheudevsacjived>| &&
    |<Table7>| &&
    |<HeaderRow/>| &&
    |<Row1/>| .

    DATA lv_bva_xml TYPE string.

    LOOP AT lt_bva INTO DATA(ls_bva).


          DATA lv_achieved_pct TYPE p LENGTH 15 DECIMALS 3.

      IF ls_bva-schedule_qty <> 0.
        lv_achieved_pct = ( ls_bva-actual_qty / ls_bva-schedule_qty ) * 100.
      ELSE.
        lv_achieved_pct = 0.
      ENDIF.

      DATA(lv_bva_row) =                                "#EC CI_NOORDER
    |<Row2>| &&
    |<matgrp>{ me->escape_xml( ls_bva-prod_name ) }</matgrp>| &&
    |<Cell2>{ ls_bva-projection_in_qty }</Cell2>| &&
    |<Cell3>{ ls_bva-schedule_qty }</Cell3>| &&
    |<Cell4>{ ls_bva-actual_qty }</Cell4>| &&
    |<Cell5>{  ls_bva-billingquantityunit }</Cell5>| &&
    |<Cell6>{ lv_achieved_pct DECIMALS = 2 }</Cell6>| &&
    |</Row2>| .

      CONCATENATE lv_bva_xml lv_bva_row INTO lv_bva_xml.

    ENDLOOP.

    DATA(lv_footer6b) =
|</Table7>| &&
|</scheudevsacjived>| &&
"debtor
|<Table8>| &&
|<HeaderRow/>| &&
|<Row1/>| &&
|<Row2>| &&
|<Cell1>{ lv_previous }</Cell1>| &&
|<Cell2>{ lv_current }</Cell2>| &&
|<Cell3>{ lv_change }</Cell3>| &&
|</Row2>| &&
|</Table8>| &&

|<Subform9/>| .


    SORT lt_so_gpr_source BY salesoffice externalproductgroup fiscyr fiscmn.

    DATA: lv_gpr_xml TYPE string.



    LOOP AT lt_so_gpr_source INTO DATA(ls_gpr)
         GROUP BY (
           salesoffice     = ls_gpr-salesoffice
           salesofficename = ls_gpr-salesofficename
         )
         INTO DATA(ls_salesoffice).

      DATA(lv_gpr_hdr) =
         |<gprtable>| &&
         |<HeaderRow>| &&
         |<SalesOffice>{ ls_salesoffice-salesofficename }</SalesOffice>| &&
         |</HeaderRow>| &&
         |<HeaderRow>| &&
         |<Month1>{ lv_so_col1 }</Month1>| &&
         |<Month2>{ lv_so_col2 }</Month2>| &&
         |<Month3>{ lv_so_col3 }</Month3>| &&
         |<Month4>{ lv_so_col4 }</Month4>| &&
         |</HeaderRow>|.

      CONCATENATE lv_gpr_xml lv_gpr_hdr INTO lv_gpr_xml.
      LOOP AT GROUP ls_salesoffice INTO DATA(ls_mats)
           GROUP BY (
             externalproductgroupname = ls_mats-externalproductgroupname
           )
           INTO DATA(ls_matgrp).

        DATA:
          lv_m1 TYPE string,
          lv_m2 TYPE string,
          lv_m3 TYPE string,
          lv_m4 TYPE string.

        CLEAR: lv_m1, lv_m2, lv_m3, lv_m4.

        LOOP AT GROUP ls_matgrp INTO DATA(ls_det).

          IF lines( lt_so_months ) >= 1
             AND ls_det-fiscyr = lt_so_months[ 1 ]-fiscyr
             AND ls_det-fiscmn = lt_so_months[ 1 ]-fiscmn.

            lv_m1 = |{ ls_det-gpr DECIMALS = 2 } %|.

          ELSEIF lines( lt_so_months ) >= 2
             AND ls_det-fiscyr = lt_so_months[ 2 ]-fiscyr
             AND ls_det-fiscmn = lt_so_months[ 2 ]-fiscmn.

            lv_m2 = |{ ls_det-gpr DECIMALS = 2 } %|.

          ELSEIF lines( lt_so_months ) >= 3
             AND ls_det-fiscyr = lt_so_months[ 3 ]-fiscyr
             AND ls_det-fiscmn = lt_so_months[ 3 ]-fiscmn.

            lv_m3 = |{ ls_det-gpr DECIMALS = 2 } %|.

          ELSEIF lines( lt_so_months ) >= 4
             AND ls_det-fiscyr = lt_so_months[ 4 ]-fiscyr
             AND ls_det-fiscmn = lt_so_months[ 4 ]-fiscmn.

            lv_m4 = |{ ls_det-gpr DECIMALS = 2 } %|.

          ENDIF.

        ENDLOOP.

        DATA(lv_gpr_row1) =
          |<Row1>| &&
          |<MatGrp>{ ls_matgrp-externalproductgroupname }</MatGrp>| &&
          |<mnthval1>{ lv_m1 }</mnthval1>| &&
          |<mnthval2>{ lv_m2 }</mnthval2>| &&
          |<mnthval3>{ lv_m3 }</mnthval3>| &&
          |<mnthval4>{ lv_m4 }</mnthval4>| &&
          |</Row1>|.
        CONCATENATE lv_gpr_xml lv_gpr_row1 INTO lv_gpr_xml.

      ENDLOOP.


      DATA:
        lv_so_net1       TYPE p LENGTH 16 DECIMALS 2,
        lv_so_net2       TYPE p LENGTH 16 DECIMALS 2,
        lv_so_net3       TYPE p LENGTH 16 DECIMALS 2,
        lv_so_net4       TYPE p LENGTH 16 DECIMALS 2,

        lv_so_cogm1      TYPE p LENGTH 16 DECIMALS 2,
        lv_so_cogm2      TYPE p LENGTH 16 DECIMALS 2,
        lv_so_cogm3      TYPE p LENGTH 16 DECIMALS 2,
        lv_so_cogm4      TYPE p LENGTH 16 DECIMALS 2,

        lv_so_freight1   TYPE p LENGTH 16 DECIMALS 2,
        lv_so_freight2   TYPE p LENGTH 16 DECIMALS 2,
        lv_so_freight3   TYPE p LENGTH 16 DECIMALS 2,
        lv_so_freight4   TYPE p LENGTH 16 DECIMALS 2,

        lv_so_profit1    TYPE p LENGTH 16 DECIMALS 2,
        lv_so_profit2    TYPE p LENGTH 16 DECIMALS 2,
        lv_so_profit3    TYPE p LENGTH 16 DECIMALS 2,
        lv_so_profit4    TYPE p LENGTH 16 DECIMALS 2,

        lv_so_total_gpr1 TYPE p LENGTH 16 DECIMALS 2,
        lv_so_total_gpr2 TYPE p LENGTH 16 DECIMALS 2,
        lv_so_total_gpr3 TYPE p LENGTH 16 DECIMALS 2,
        lv_so_total_gpr4 TYPE p LENGTH 16 DECIMALS 2.

*  CLEAR:
*    lv_so_net1, lv_so_net2, lv_so_net3, lv_so_net4,
*    lv_so_cogm1, lv_so_cogm2, lv_so_cogm3, lv_so_cogm4,
*    lv_so_freight1, lv_so_freight2, lv_so_freight3, lv_so_freight4.
      CLEAR:
        lv_so_net1, lv_so_net2, lv_so_net3, lv_so_net4,
        lv_so_cogm1, lv_so_cogm2, lv_so_cogm3, lv_so_cogm4,
        lv_so_freight1, lv_so_freight2, lv_so_freight3, lv_so_freight4,
        lv_so_profit1, lv_so_profit2, lv_so_profit3, lv_so_profit4,
        lv_so_total_gpr1, lv_so_total_gpr2, lv_so_total_gpr3, lv_so_total_gpr4.

      LOOP AT GROUP ls_salesoffice INTO DATA(ls_total).

        IF lines( lt_so_months ) >= 1
           AND ls_total-fiscyr = lt_so_months[ 1 ]-fiscyr
           AND ls_total-fiscmn = lt_so_months[ 1 ]-fiscmn.

          lv_so_net1 += ls_total-netamount.
*          lv_so_cogm1 += ls_total-cogm.
*          lv_so_freight1 += ls_total-freight.
          lv_so_profit1 += ls_total-profit.

        ELSEIF lines( lt_so_months ) >= 2
           AND ls_total-fiscyr = lt_so_months[ 2 ]-fiscyr
           AND ls_total-fiscmn = lt_so_months[ 2 ]-fiscmn.

          lv_so_net2 += ls_total-netamount.
*          lv_so_cogm2 += ls_total-cogm.
*          lv_so_freight2 += ls_total-freight.
          lv_so_profit2 += ls_total-profit.

        ELSEIF lines( lt_so_months ) >= 3
           AND ls_total-fiscyr = lt_so_months[ 3 ]-fiscyr
           AND ls_total-fiscmn = lt_so_months[ 3 ]-fiscmn.

          lv_so_net3 += ls_total-netamount.
*          lv_so_cogm3 += ls_total-cogm.
*          lv_so_freight3 += ls_total-freight.
          lv_so_profit3 += ls_total-profit.

        ELSEIF lines( lt_so_months ) >= 4
           AND ls_total-fiscyr = lt_so_months[ 4 ]-fiscyr
           AND ls_total-fiscmn = lt_so_months[ 4 ]-fiscmn.

          lv_so_net4 += ls_total-netamount.
          lv_so_cogm4 += ls_total-cogm.
          lv_so_freight4 += ls_total-freight.
          lv_so_profit4 += ls_total-profit.

        ENDIF.

      ENDLOOP.

      IF lv_so_net1 <> 0.
*        lv_so_profit1 = lv_so_net1 - lv_so_cogm1 - lv_so_freight1.
        lv_so_total_gpr1 = ( lv_so_profit1 * 100 ) / lv_so_net1.
      ENDIF.

      IF lv_so_net2 <> 0.
*        lv_so_profit2 = lv_so_net2 - lv_so_cogm2 - lv_so_freight2.
        lv_so_total_gpr2 = ( lv_so_profit2 * 100 ) / lv_so_net2.
      ENDIF.

      IF lv_so_net3 <> 0.
*        lv_so_profit3 = lv_so_net3 - lv_so_cogm3 - lv_so_freight3.
        lv_so_total_gpr3 = ( lv_so_profit3 * 100 ) / lv_so_net3.
      ENDIF.

      IF lv_so_net4 <> 0.
*        lv_so_profit4 = lv_so_net4 - lv_so_cogm4 - lv_so_freight4.
        lv_so_total_gpr4 = ( lv_so_profit4 * 100 ) / lv_so_net4.
      ENDIF.


      DATA(lv_gpr_footer) =
           |<Row2>| &&
           |<GPR1>{ lv_so_total_gpr1 DECIMALS = 2 } %</GPR1>| &&
           |<GPR2>{ lv_so_total_gpr2 DECIMALS = 2 } %</GPR2>| &&
           |<GPR3>{ lv_so_total_gpr3 DECIMALS = 2 } %</GPR3>| &&
           |<GPR4>{ lv_so_total_gpr4 DECIMALS = 2 } %</GPR4>| &&
           |</Row2>| &&
           |<Row3>| &&
           |<SA1>{ lv_so_net1 DECIMALS = 2 }</SA1>| &&
           |<SA2>{ lv_so_net2 DECIMALS = 2 }</SA2>| &&
           |<SA3>{ lv_so_net3 DECIMALS = 2 }</SA3>| &&
           |<SA4>{ lv_so_net4 DECIMALS = 2 }</SA4>| &&
           |</Row3>| &&
           |</gprtable>|.

      CONCATENATE lv_gpr_xml lv_gpr_footer INTO lv_gpr_xml.

    ENDLOOP.

    DATA(lv_footer9) =
      |</form1>|.

    DATA ls_ztbgpr TYPE ztbgpr_str_d.

    ls_ztbgpr-mandt        = sy-mandt.
    ls_ztbgpr-companycode  = io_companycode.
    ls_ztbgpr-fiscalyear   = lv_fiscyear.
    ls_ztbgpr-fiscalperiod = lv_fiscperiod.
    ls_ztbgpr-profit       = lv_pro_diff.
    ls_ztbgpr-loss         = lv_loss_diff.
    ls_ztbgpr-be_value     = lv_bevalue.
    ls_ztbgpr-be_date      = lv_bedate.
    ls_ztbgpr-gross        = lv_gross_total.
    ls_ztbgpr-postingdate  = lv_today.
    ls_ztbgpr-gpr          = lv_bel.
    MODIFY ztbgpr_str_d FROM @ls_ztbgpr.
    IF sy-subrc = 0.
      COMMIT WORK.
    ENDIF.

    CONCATENATE lv_header     lv_gr_xml      INTO rv_xml.
    CONCATENATE rv_xml        lv_footer1     INTO rv_xml.
    CONCATENATE rv_xml        lv_exp_xml     INTO rv_xml.
    CONCATENATE rv_xml        lv_footer2     INTO rv_xml.
    CONCATENATE rv_xml        lv_holca_xml   INTO rv_xml.
    CONCATENATE rv_xml        lv_footer3     INTO rv_xml.
    CONCATENATE rv_xml        lv_cheeyar_xml INTO rv_xml.
    CONCATENATE rv_xml        lv_footer4     INTO rv_xml.
    CONCATENATE rv_xml        lv_grp_lm      INTO rv_xml.
    CONCATENATE rv_xml        lv_footer5     INTO rv_xml.
    CONCATENATE rv_xml        lv_grp_wise    INTO rv_xml.
    CONCATENATE rv_xml        lv_footer6     INTO rv_xml.
    CONCATENATE rv_xml        lv_bva_xml     INTO rv_xml.
    CONCATENATE rv_xml        lv_footer6b    INTO rv_xml.
    CONCATENATE rv_xml        lv_gpr_xml     INTO rv_xml.
    CONCATENATE rv_xml        lv_footer9     INTO rv_xml.

  ENDMETHOD.
ENDCLASS.
