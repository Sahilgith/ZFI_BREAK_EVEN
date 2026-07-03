CLASS zcl_break_even_mail_job DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.

    INTERFACES if_oo_adt_classrun.
    INTERFACES if_apj_dt_exec_object.
    INTERFACES if_apj_rt_exec_object.

    TYPES:
      BEGIN OF ty_pending_cc,
        companycode TYPE zdb_break_even_n-companycode,
        postingdate TYPE zdb_break_even_n-postingdate,
        send_mail   TYPE zdb_break_even_n-send_mail,
        m_ind       TYPE zdb_break_even_n-m_ind,
      END OF ty_pending_cc.

    TYPES tt_pending_cc TYPE STANDARD TABLE OF ty_pending_cc WITH EMPTY KEY.

    CLASS-METHODS fetch_company_codes
      EXPORTING
        et_companies TYPE tt_pending_cc.

    CLASS-METHODS generate_pdfs
      IMPORTING
        it_companies   TYPE tt_pending_cc
        iv_today       TYPE budat
      EXPORTING
        ev_job_message TYPE string.

    CLASS-METHODS send_mails
      IMPORTING
        it_companies   TYPE tt_pending_cc
        iv_today       TYPE budat
      EXPORTING
        ev_job_message TYPE string.

ENDCLASS.



CLASS ZCL_BREAK_EVEN_MAIL_JOB IMPLEMENTATION.


  METHOD if_oo_adt_classrun~main.

    DATA: lt_companies TYPE tt_pending_cc,
          lv_msg_pdf   TYPE string,
          lv_msg_mail  TYPE string.

    DATA(lv_today) = cl_abap_context_info=>get_system_date( ).

    zcl_break_even_mail_job=>fetch_company_codes(
      IMPORTING
        et_companies = lt_companies ).

    out->write(
      |Company Codes Found : { lines( lt_companies ) }|
    ).

    IF lt_companies IS INITIAL.
      out->write( 'No Company Codes Found For Today' ).
      RETURN.
    ENDIF.

    zcl_break_even_mail_job=>generate_pdfs(
      EXPORTING
        it_companies   = lt_companies
        iv_today       = lv_today
      IMPORTING
        ev_job_message = lv_msg_pdf ).

    out->write( lv_msg_pdf ).

    zcl_break_even_mail_job=>send_mails(
      EXPORTING
        it_companies   = lt_companies
        iv_today       = lv_today
      IMPORTING
        ev_job_message = lv_msg_mail ).

    out->write( lv_msg_mail ).

  ENDMETHOD.


  METHOD fetch_company_codes.

    DATA(lv_today) = cl_abap_context_info=>get_system_date( ).

*    SELECT DISTINCT
*           companycode,
*           postingdate,
*           send_mail,
*           m_ind
*      FROM zdb_break_even_n
*      WHERE postingdate = @lv_today
*      INTO TABLE @et_companies.
  SELECT DISTINCT
         companycode
*         m_ind
    FROM zdb_break_even_n
    INTO TABLE @et_companies.

  ENDMETHOD.


  METHOD generate_pdfs.

    DATA: lv_success TYPE i,
          lv_failed  TYPE i.

    LOOP AT it_companies INTO DATA(ls_company).

      TRY.

          DATA(lo_pdf_job) = NEW zbg_break_even(
            iv_companycode = CONV bukrs( ls_company-companycode )
            iv_date        = iv_today
            iv_pdf         = abap_false
            iv_m_ind       = abap_true ).

          lo_pdf_job->if_bgmc_op_single_tx_uncontr~execute( ).

          COMMIT WORK AND WAIT.

          lv_success = lv_success + 1.

        CATCH cx_root INTO DATA(lx_pdf).

          lv_failed = lv_failed + 1.

      ENDTRY.

    ENDLOOP.

    ev_job_message =
      |PDF Generation : { lv_success } Success, { lv_failed } Failed|.

  ENDMETHOD.


  METHOD send_mails.

    DATA: lv_success TYPE i,
          lv_failed  TYPE i.

    LOOP AT it_companies INTO DATA(ls_company).

      TRY.

          DATA(lo_mail_job) = NEW zbg_break_even(
            iv_companycode = CONV bukrs( ls_company-companycode )
            iv_date        = iv_today
            iv_pdf         = abap_true
            iv_m_ind       = abap_true ).

          lo_mail_job->if_bgmc_op_single_tx_uncontr~execute( ).

          COMMIT WORK AND WAIT.

          lv_success = lv_success + 1.

        CATCH cx_root INTO DATA(lx_mail).

          lv_failed = lv_failed + 1.

      ENDTRY.

    ENDLOOP.

    ev_job_message =
      |Mail Sending : { lv_success } Success, { lv_failed } Failed|.

  ENDMETHOD.


  METHOD if_apj_dt_exec_object~get_parameters.

    CLEAR:
      et_parameter_def,
      et_parameter_val.

  ENDMETHOD.


  METHOD if_apj_rt_exec_object~execute.

    DATA:
      application_log           TYPE REF TO if_bali_log,
      application_log_free_text TYPE REF TO if_bali_free_text_setter.

    DATA:
      lt_companies TYPE tt_pending_cc,
      lv_msg_pdf   TYPE string,
      lv_msg_mail  TYPE string,
      lv_message   TYPE string.

    TRY.

        DATA(lv_today) =
          cl_abap_context_info=>get_system_date( ).

        zcl_break_even_mail_job=>fetch_company_codes(
          IMPORTING
            et_companies = lt_companies ).

        IF lt_companies IS NOT INITIAL.

          zcl_break_even_mail_job=>generate_pdfs(
            EXPORTING
              it_companies   = lt_companies
              iv_today       = lv_today
            IMPORTING
              ev_job_message = lv_msg_pdf ).

          zcl_break_even_mail_job=>send_mails(
            EXPORTING
              it_companies   = lt_companies
              iv_today       = lv_today
            IMPORTING
              ev_job_message = lv_msg_mail ).

          lv_message =
            lv_msg_pdf && space &&
            lv_msg_mail.

        ELSE.

          lv_message =
            'No Company Codes Found For Processing'.

        ENDIF.

        application_log =
          cl_bali_log=>create_with_header(
            header =
              cl_bali_header_setter=>create(
                object    = 'XYZ'
                subobject = 'INSERT' ) ).

        application_log_free_text =
          cl_bali_free_text_setter=>create(
            severity =
              if_bali_constants=>c_severity_information
            text =
              CONV #( lv_message ) ).

        application_log->add_item(
          item = application_log_free_text ).

        cl_bali_log_db=>get_instance( )->save_log(
          log                        = application_log
          assign_to_current_appl_job = abap_true ).

      CATCH cx_root INTO DATA(lx_root).

        DATA(lv_error) =
          lx_root->get_text( ).

    ENDTRY.

  ENDMETHOD.
ENDCLASS.
