do $$
declare def text;
begin
 if not (select relrowsecurity from pg_class where oid='pulse_private.paystack_orders'::regclass) then raise exception 'Paystack orders RLS is disabled'; end if;
 if has_table_privilege('anon','pulse_private.paystack_orders','select') or has_table_privilege('authenticated','pulse_private.paystack_orders','select') then raise exception 'Client can read Paystack orders'; end if;
 if not has_function_privilege('service_role','public.pulse_paystack_order_service(uuid,text,uuid,text,numeric,bigint,text,text)','execute') then raise exception 'Service role cannot call Paystack order service'; end if;
 if has_function_privilege('authenticated','public.pulse_paystack_order_service(uuid,text,uuid,text,numeric,bigint,text,text)','execute') then raise exception 'Authenticated users can call privileged Paystack order service'; end if;
 select pg_get_functiondef('pulse_private.credit_coins(uuid,text,text,integer,integer)'::regprocedure) into def;
 if position('paystack-live' in def)=0 then raise exception 'Paystack wallet fulfillment provider missing'; end if;
 if not exists(select 1 from pg_constraint where conrelid='pulse_private.paystack_orders'::regclass and position('checkout[.]paystack[.]com' in pg_get_constraintdef(oid))>0) then raise exception 'Paystack checkout host constraint missing'; end if;
end $$;
