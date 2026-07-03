CLASS zbg_break_even DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC .

  PUBLIC SECTION.
     INTERFACES if_bgmc_operation .
    INTERFACES if_bgmc_op_single_tx_uncontr .
    INTERFACES if_serializable_object .


    METHODS constructor
      IMPORTING
        iv_companycode type I_JournalEntryItem-CompanyCode
        iv_date type budat
        iv_pdf  TYPE abap_boolean
        iv_m_ind TYPE abap_boolean.


  PROTECTED SECTION.

  DATA : im_companycode type I_JournalEntryItem-CompanyCode,
         im_post type budat,
         im_pdf  TYPE abap_boolean,
           im_ind  TYPE abap_boolean.



             METHODS modify
      RAISING
        cx_bgmc_operation.
  PRIVATE SECTION.
ENDCLASS.



CLASS ZBG_BREAK_EVEN IMPLEMENTATION.


 METHOD constructor.
    im_companycode = iv_companycode.
    im_ind  = iv_m_ind.
    im_post = iv_date.
    im_pdf = iv_pdf.
  ENDMETHOD.


  METHOD if_bgmc_op_single_tx_uncontr~execute.
    modify( ).
  ENDMETHOD.


  METHOD modify.
   DATA : wa_data TYPE zdb_break_even_n.  "<-write your table name
    DATA :lv_pdftest TYPE string.
    DATA lo_pfd TYPE REF TO zcl_break_even.  "<-write your logic class

    IF im_pdf = abap_false.


    CREATE OBJECT lo_pfd
     exporTING
    iv_date = im_post.

    lo_pfd->get_pdf_64( EXPORTING  io_companycode = im_companycode   RECEIVING pdf_64 = DATA(pdf_64) ).


    wa_data-companycode = im_companycode.
    wa_data-base64 = pdf_64.
    wa_data-postingdate = im_post.
    wa_data-m_ind    = im_ind.

    MODIFY zdb_break_even_n FROM @wa_data.  "<-write your table name
  ENDIF.

   IF im_pdf = abap_true.

      DATA: lv_saved_pdf TYPE string,
          lv_msg   TYPE string,
          lv_email TYPE string,
            lv_post_date  TYPE budat.

      " ✅ Read saved base64 PDF from table
*      SELECT SINGLE base64
*        FROM zdb_break_even_n
*        WHERE companycode        = @im_companycode
*        INTO @lv_saved_pdf.

  SELECT SINGLE base64, postingdate
    FROM zdb_break_even_n
    WHERE companycode = @im_companycode
    INTO (@lv_saved_pdf, @lv_post_date).

      IF lv_saved_pdf IS INITIAL.
        " PDF not found — generate fresh
        DATA lo_pfd2 TYPE REF TO zcl_break_even.

        CREATE OBJECT lo_pfd2
          EXPORTING
            iv_date = im_post.

        lo_pfd2->get_pdf_64(
          EXPORTING
*            io_accountingdoc = im_docno
            io_companycode   = im_companycode

          RECEIVING
            pdf_64 = lv_saved_pdf
        ).
      ENDIF.

      IF lv_saved_pdf IS INITIAL.
        RETURN.  " nothing to send
      ENDIF.

*      " ✅ Get customer email
*      SELECT SINGLE emailaddress
*        FROM i_addressemailaddress_2
*        WITH PRIVILEGED ACCESS
*        WHERE addressid IN (
*          SELECT addressnumber
*            FROM i_businesspartneraddressusage
*            WHERE businesspartner = @im_bill
*        )
*        INTO @lv_email.
*
*      IF lv_email IS INITIAL.
*        SELECT SINGLE emailaddress
*          FROM i_addressemailaddress_2
*          WITH PRIVILEGED ACCESS
*          WHERE addressid IN (
*            SELECT independentaddressid
*              FROM i_businesspartner
*              WHERE businesspartner = @im_bill
*          )
*          INTO @lv_email.
*      ENDIF.

      " ✅ Send mail with saved PDF
      zcl_break_mail_new=>send_mail(
        EXPORTING
*          iv_customer      = im_bill
          iv_companycode   = im_companycode
*          iv_accountingdoc = im_docno
           iv_datee = lv_post_date
          iv_pdf64         = lv_saved_pdf   " ✅ pass saved PDF
*          iv_email         = lv_email
        IMPORTING
          ev_message       = lv_msg
      ).

      " ✅ Update send status in table
      UPDATE zdb_break_even_n
        SET send_mail = @lv_msg
        WHERE companycode        = @im_companycode.

    ENDIF.

  ENDMETHOD.
ENDCLASS.
