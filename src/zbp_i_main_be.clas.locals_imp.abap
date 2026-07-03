CLASS lsc_zi_main_be DEFINITION INHERITING FROM cl_abap_behavior_saver.
  PROTECTED SECTION.

    METHODS save_modified REDEFINITION.

    METHODS cleanup_finalize REDEFINITION.

ENDCLASS.


CLASS lsc_zi_main_be IMPLEMENTATION.

  METHOD save_modified.
  DATA lo_pfd TYPE REF TO zcl_break_even.  "<-write your class name
    DATA wa_data TYPE zdb_break_even_n.  "<-write your table name
    CREATE OBJECT lo_pfd.

    IF update-zi_main_doc IS NOT INITIAL."<-write your interface name

      LOOP AT update-zi_main_doc INTO DATA(ls_data)."<-write your interface name

        DATA(new) = NEW zbg_break_even(  iv_companycode = ls_data-companycode iv_date = ls_data-postingdate iv_m_ind = ls_data-m_ind iv_pdf = ls_data-pdf_ind )."<-write your background process class

        DATA background_process TYPE REF TO if_bgmc_process_single_op.

        TRY.

            background_process = cl_bgmc_process_factory=>get_default( )->create( ).

            background_process->set_operation_tx_uncontrolled( new ).

            IF ls_data-m_ind EQ 'X'.
*                 MOVE-CORRESPONDING ls_data TO wa_data.
              wa_data-companycode = ls_data-CompanyCode.
              wa_data-base64 = ls_data-base64.
              wa_data-m_ind    = ls_data-m_ind.
              wa_data-pdf_ind    = ls_data-pdf_ind. .
              MODIFY zdb_break_even_n FROM @wa_data.  "<-write your table name
            ENDIF.

            background_process->save_for_execution( ).

          CATCH cx_bgmc INTO DATA(exception).
            "handle exception
        ENDTRY.

      ENDLOOP.
    ENDIF.

  ENDMETHOD.

  METHOD cleanup_finalize.
  ENDMETHOD.

ENDCLASS.

CLASS lhc_zi_main_doc DEFINITION INHERITING FROM cl_abap_behavior_handler.
  PRIVATE SECTION.

    METHODS get_instance_features FOR INSTANCE FEATURES
      IMPORTING keys REQUEST requested_features FOR zi_main_doc RESULT result.

    METHODS get_instance_authorizations FOR INSTANCE AUTHORIZATION
      IMPORTING keys REQUEST requested_authorizations FOR zi_main_doc RESULT result.

    METHODS zprint FOR MODIFY
      IMPORTING keys FOR ACTION zi_main_doc~zprint RESULT result.

         METHODS zsendmail FOR MODIFY
      IMPORTING keys FOR ACTION zi_main_doc~zsendmail RESULT result.

ENDCLASS.

CLASS lhc_zi_main_doc IMPLEMENTATION.

  METHOD get_instance_features.
  ENDMETHOD.

  METHOD get_instance_authorizations.
  ENDMETHOD.

  METHOD zprint.


   DATA lv_id    TYPE zdb_break_even_n-postingdate.
   DATA lo_pfd TYPE REF TO zcl_break_even. "<-write your logic class


    READ ENTITIES OF zi_main_be IN LOCAL MODE "<-write your interface name
           ENTITY zi_main_doc   "<-write your interface name
          ALL FIELDS WITH CORRESPONDING #( keys )
          RESULT DATA(lt_result).

            READ TABLE keys INTO DATA(ls_key) INDEX 1.

    IF sy-subrc = 0.
      lv_id = ls_key-%param-postingdate.

    ENDIF.

              CREATE OBJECT lo_pfd
              expoRTING
              iv_date = lv_id.


*          DATA(lv_postdate) = keys[ 1 ]-%param-postingdate.

    LOOP AT lt_result INTO DATA(lw_result).


*lo_pfd = NEW zcl_break_even( ).
*
*
*
*lo_pfd->get_pdf_64(
*  io_companycode = lw_result-CompanyCode
*  io_post = lw_result-PostingDate
*).
      DATA : update_lines TYPE TABLE FOR UPDATE  zi_main_be,   "<-write your interface name
             update_line  TYPE STRUCTURE FOR UPDATE  zi_main_be.   "<-write your interface name

      update_line-%tky                   = lw_result-%tky.
      update_line-base64                 = 'A'.
       update_line-postingdate                 = lv_id.
      IF update_line-base64 IS NOT INITIAL.

        APPEND update_line TO update_lines.

        MODIFY ENTITIES OF  zi_main_be IN LOCAL MODE    "<-write your interface name
         ENTITY zi_main_doc    "<-write your interface behaviour definition name
           UPDATE
           FIELDS ( base64 postingdate )
           WITH update_lines
         REPORTED reported
         FAILED failed
         MAPPED mapped.

        READ ENTITIES OF zi_main_be IN LOCAL MODE  ENTITY zi_main_doc  "<-write your interface name and behaviour definition name
            ALL FIELDS WITH CORRESPONDING #( lt_result ) RESULT DATA(lt_final).

        result =  VALUE #( FOR  lw_final IN  lt_final ( %tky = lw_final-%tky
         %param = lw_final  )  ).

        APPEND VALUE #( %tky = keys[ 1 ]-%tky
                        %msg = new_message_with_text(
                        severity = if_abap_behv_message=>severity-success
                        text = 'PDF Generated!, Please Wait for 30 Sec' )
                         ) TO reported-zi_main_doc.    "<-write your interface behaviour definition name

      ELSE.

      ENDIF.
    ENDLOOP.


  ENDMETHOD.


METHOD zsendmail.
  DATA: lt_update TYPE TABLE FOR UPDATE ZI_MAIN_BE,
        ls_update TYPE STRUCTURE FOR UPDATE ZI_MAIN_BE.

  READ ENTITIES OF ZI_MAIN_BE IN LOCAL MODE
    ENTITY zi_main_doc
    ALL FIELDS WITH CORRESPONDING #( keys )
    RESULT DATA(lt_data).

  LOOP AT lt_data INTO DATA(ls_data).

    CLEAR ls_update.

    ls_update-%tky  = ls_data-%tky.
    ls_update-pdf_ind = abap_true.

    APPEND ls_update TO lt_update.


  ENDLOOP.

  MODIFY ENTITIES OF ZI_MAIN_BE IN LOCAL MODE
    ENTITY zi_main_doc
    UPDATE FIELDS ( pdf_ind )
    WITH lt_update
    REPORTED reported
    FAILED failed.

  APPEND VALUE #(
    %tky = keys[ 1 ]-%tky
    %msg = new_message_with_text(
              severity = if_abap_behv_message=>severity-success
              text     = 'Mail request submited successfully'
           )
  ) TO reported-zi_main_doc.

  ENDMETHOD.
ENDCLASS.
