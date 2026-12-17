create or replace function public.ia_personal_create_device_pairing_session(
  p_owner_id uuid,
  p_code_hash bytea,
  p_expires_at timestamptz
)
returns table(pairing_session_id uuid)
language plpgsql
set search_path = ''
as $function$
declare
  v_id uuid;
begin
  if p_owner_id is null
     or p_code_hash is null
     or octet_length(p_code_hash) <> 32
     or p_expires_at is null
     or p_expires_at <= clock_timestamp()
     or p_expires_at > clock_timestamp() + interval '6 minutes' then
    raise exception using errcode = '22023', message = 'invalid_pairing_session';
  end if;

  -- Serializa la emisión por propietario para evitar dos códigos vigentes
  -- si llegan solicitudes simultáneas desde varias pestañas o dispositivos.
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtext(p_owner_id::text),
    0
  );

  delete from private.device_pairing_sessions
   where owner_id = p_owner_id
     and consumed_at is null;

  insert into private.device_pairing_sessions(owner_id, code_hash, expires_at)
  values (p_owner_id, p_code_hash, p_expires_at)
  returning id into v_id;

  return query select v_id;
end;
$function$;
