-- ============================================================================
-- CompTing - Supabase Database Migration Script (Clean & Idempotent)
-- Aman dijalankan berulang kali di Supabase SQL Editor (baik DB baru maupun lama).
-- ============================================================================

-- 0. PASTIKAN TABEL DASAR ADA (aman untuk DB baru maupun DB eksisting)
CREATE TABLE IF NOT EXISTS public.profiles (
  id uuid NOT NULL,
  full_name text NOT NULL,
  email text,
  role text NOT NULL DEFAULT 'staf'::text,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT profiles_pkey PRIMARY KEY (id),
  CONSTRAINT profiles_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id)
);

CREATE TABLE IF NOT EXISTS public.cost_centers (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  code text NOT NULL UNIQUE,
  name text NOT NULL,
  description text,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT cost_centers_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS public.accounts (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  name text NOT NULL UNIQUE,
  type text NOT NULL CHECK (type = ANY (ARRAY['kas'::text, 'bank'::text, 'ewallet'::text])),
  account_number text,
  is_petty_cash boolean NOT NULL DEFAULT false,
  balance numeric NOT NULL DEFAULT 0,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT accounts_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS public.categories (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  name text NOT NULL,
  type text NOT NULL CHECK (type = ANY (ARRAY['income'::text, 'expense'::text])),
  cost_center text NOT NULL DEFAULT 'Umum'::text,
  cost_center_id uuid REFERENCES public.cost_centers(id) ON DELETE SET NULL,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT categories_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS public.transactions (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  transaction_code text,
  user_id uuid NOT NULL REFERENCES public.profiles(id),
  account_id uuid NOT NULL REFERENCES public.accounts(id),
  category_id uuid NOT NULL REFERENCES public.categories(id),
  cost_center_id uuid REFERENCES public.cost_centers(id) ON DELETE SET NULL,
  type text NOT NULL CHECK (type = ANY (ARRAY['income'::text, 'expense'::text])),
  amount numeric NOT NULL CHECK (amount > 0::numeric),
  base_amount numeric,
  is_ppn boolean NOT NULL DEFAULT false,
  ppn_rate numeric NOT NULL DEFAULT 11,
  ppn_amount numeric NOT NULL DEFAULT 0,
  is_pph boolean NOT NULL DEFAULT false,
  pph_rate numeric NOT NULL DEFAULT 2,
  pph_amount numeric NOT NULL DEFAULT 0,
  funding_source text NOT NULL DEFAULT 'company_cash'::text,
  reimbursement_status text,
  transaction_date date NOT NULL DEFAULT CURRENT_DATE,
  description text NOT NULL CHECK (length(TRIM(BOTH FROM description)) > 0),
  receipt_url text,
  status text NOT NULL DEFAULT 'pending'::text CHECK (status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text])),
  rejection_note text,
  resubmitted_count integer NOT NULL DEFAULT 0,
  approved_by uuid REFERENCES public.profiles(id),
  approved_at timestamp with time zone,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  updated_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT transactions_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS public.debts_receivables (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  type text NOT NULL CHECK (type = ANY (ARRAY['utang'::text, 'piutang'::text])),
  party_name text NOT NULL CHECK (length(TRIM(BOTH FROM party_name)) > 0),
  invoice_number text,
  amount numeric NOT NULL CHECK (amount > 0::numeric),
  paid_amount numeric NOT NULL DEFAULT 0 CHECK (paid_amount >= 0::numeric),
  due_date date NOT NULL,
  status text NOT NULL DEFAULT 'unpaid'::text,
  notes text,
  is_reimbursement boolean NOT NULL DEFAULT false,
  employee_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  payment_proof_url text,
  approval_status text NOT NULL DEFAULT 'none'::text,
  requested_account_id uuid REFERENCES public.accounts(id) ON DELETE SET NULL,
  requested_payment_amount numeric,
  linked_transaction_id uuid REFERENCES public.transactions(id),
  created_by uuid REFERENCES public.profiles(id),
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT debts_receivables_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS public.ledger_entries (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  transaction_id uuid NOT NULL UNIQUE REFERENCES public.transactions(id),
  account_id uuid NOT NULL REFERENCES public.accounts(id),
  entry_type text NOT NULL CHECK (entry_type = ANY (ARRAY['credit'::text, 'debit'::text])),
  amount numeric NOT NULL CHECK (amount > 0::numeric),
  balance_after numeric NOT NULL,
  recorded_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT ledger_entries_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS public.audit_logs (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  actor_id uuid REFERENCES public.profiles(id),
  action text NOT NULL CHECK (action = ANY (ARRAY['INSERT'::text, 'UPDATE'::text, 'DELETE'::text])),
  target_table text NOT NULL,
  target_id uuid NOT NULL,
  details jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT audit_logs_pkey PRIMARY KEY (id)
);

-- Aktifkan RLS di seluruh tabel
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cost_centers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.debts_receivables ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ledger_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;

-- Pastikan role authenticated memiliki hak tabel dasar (tetap dibatasi penuh oleh RLS)
GRANT SELECT, UPDATE ON public.profiles TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.cost_centers TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.accounts TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.categories TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.transactions TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.debts_receivables TO authenticated;
GRANT SELECT ON public.ledger_entries TO authenticated;
GRANT SELECT ON public.audit_logs TO authenticated;

-- 1. PROFILES: Tambah role 'admin', kolom 'email', dan 'is_active'
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS email text,
  ADD COLUMN IF NOT EXISTS is_active boolean NOT NULL DEFAULT true;

ALTER TABLE public.profiles
  DROP CONSTRAINT IF EXISTS profiles_role_check;

ALTER TABLE public.profiles
  ADD CONSTRAINT profiles_role_check
  CHECK (role = ANY (ARRAY['staf'::text, 'finance'::text, 'manager'::text, 'admin'::text]));

-- Sinkronisasi email dari auth.users ke profiles
UPDATE public.profiles p
SET email = u.email
FROM auth.users u
WHERE p.id = u.id AND (p.email IS NULL OR p.email = '');

-- 2. COST CENTERS: Data default master cost center
INSERT INTO public.cost_centers (code, name, description)
VALUES
  ('UMM', 'Umum', 'Biaya dan pendapatan operasional umum'),
  ('OPS', 'Operasional Pusat', 'Operasional harian kantor dan lapangan'),
  ('MKT', 'Marketing', 'Promosi, iklan, dan akuisisi pelanggan'),
  ('PRJ', 'Proyek', 'Biaya dan pendapatan khusus proyek klien')
ON CONFLICT (code) DO NOTHING;

-- 3. ACCOUNTS (Kas & Bank): Tambah nomor rekening dan penanda Kas Kecil (Petty Cash)
ALTER TABLE public.accounts
  ADD COLUMN IF NOT EXISTS account_number text,
  ADD COLUMN IF NOT EXISTS is_petty_cash boolean NOT NULL DEFAULT false;

-- 4. CATEGORIES: Relasi opsional ke cost_centers
ALTER TABLE public.categories
  ADD COLUMN IF NOT EXISTS cost_center_id uuid REFERENCES public.cost_centers(id) ON DELETE SET NULL;

-- 5. TRANSACTIONS: Kolom extended (kode, tanggal, pajak, sumber dana, resubmit)
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS transaction_code text,
  ADD COLUMN IF NOT EXISTS transaction_date date NOT NULL DEFAULT CURRENT_DATE,
  ADD COLUMN IF NOT EXISTS cost_center_id uuid REFERENCES public.cost_centers(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS approved_at timestamp with time zone,
  ADD COLUMN IF NOT EXISTS funding_source text NOT NULL DEFAULT 'company_cash',
  ADD COLUMN IF NOT EXISTS reimbursement_status text,
  ADD COLUMN IF NOT EXISTS base_amount numeric,
  ADD COLUMN IF NOT EXISTS is_ppn boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS ppn_rate numeric NOT NULL DEFAULT 11,
  ADD COLUMN IF NOT EXISTS ppn_amount numeric NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS is_pph boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS pph_rate numeric NOT NULL DEFAULT 2,
  ADD COLUMN IF NOT EXISTS pph_amount numeric NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS resubmitted_count integer NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS updated_at timestamp with time zone NOT NULL DEFAULT now();

ALTER TABLE public.transactions
  DROP CONSTRAINT IF EXISTS transactions_funding_source_check;
ALTER TABLE public.transactions
  ADD CONSTRAINT transactions_funding_source_check
  CHECK (funding_source = ANY (ARRAY['company_cash'::text, 'petty_cash'::text, 'reimbursement'::text]));

ALTER TABLE public.transactions
  DROP CONSTRAINT IF EXISTS transactions_reimbursement_status_check;
ALTER TABLE public.transactions
  ADD CONSTRAINT transactions_reimbursement_status_check
  CHECK (reimbursement_status IS NULL OR reimbursement_status = ANY (ARRAY['unpaid'::text, 'paid'::text]));

-- Hapus trigger lama pada transactions agar tidak bentrok
DO $do$
DECLARE
  r record;
BEGIN
  FOR r IN
    SELECT t.tgname
    FROM pg_trigger t
    JOIN pg_proc p ON p.oid = t.tgfoid
    WHERE t.tgrelid = 'public.transactions'::regclass
      AND NOT t.tgisinternal
      AND p.proname IN ('handle_transaction_status_change', 'fn_handle_transaction_workflow')
  LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS %I ON public.transactions;', r.tgname);
  END LOOP;
END;
$do$;

-- Backfill base_amount dan transaction_code secara aman
ALTER TABLE public.transactions DISABLE TRIGGER USER;

UPDATE public.transactions
SET base_amount = amount
WHERE base_amount IS NULL;

UPDATE public.transactions
SET transaction_code = 'TRX-' || to_char(created_at, 'YYYYMMDD') || '-' || upper(substring(id::text, 1, 6))
WHERE transaction_code IS NULL;

ALTER TABLE public.transactions ENABLE TRIGGER USER;

CREATE INDEX IF NOT EXISTS idx_transactions_created_at ON public.transactions (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_transactions_status ON public.transactions (status);
CREATE INDEX IF NOT EXISTS idx_transactions_user_id ON public.transactions (user_id);
CREATE INDEX IF NOT EXISTS idx_transactions_funding_source ON public.transactions (funding_source);

-- 6. DEBTS & RECEIVABLES: Invoice, pembayaran parsial, reimbursement, approval bayar utang
ALTER TABLE public.debts_receivables
  ADD COLUMN IF NOT EXISTS invoice_number text,
  ADD COLUMN IF NOT EXISTS paid_amount numeric NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS is_reimbursement boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS employee_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS payment_proof_url text,
  ADD COLUMN IF NOT EXISTS approval_status text NOT NULL DEFAULT 'none',
  ADD COLUMN IF NOT EXISTS requested_account_id uuid REFERENCES public.accounts(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS requested_payment_amount numeric;

ALTER TABLE public.debts_receivables
  DROP CONSTRAINT IF EXISTS debts_receivables_status_check;
ALTER TABLE public.debts_receivables
  ADD CONSTRAINT debts_receivables_status_check
  CHECK (status = ANY (ARRAY['unpaid'::text, 'partial'::text, 'paid'::text]));

ALTER TABLE public.debts_receivables
  DROP CONSTRAINT IF EXISTS debts_receivables_approval_status_check;
ALTER TABLE public.debts_receivables
  ADD CONSTRAINT debts_receivables_approval_status_check
  CHECK (approval_status = ANY (ARRAY['none'::text, 'pending'::text, 'approved'::text, 'rejected'::text]));

ALTER TABLE public.debts_receivables DISABLE TRIGGER USER;

UPDATE public.debts_receivables
SET paid_amount = amount
WHERE status = 'paid' AND paid_amount = 0;

ALTER TABLE public.debts_receivables ENABLE TRIGGER USER;

CREATE INDEX IF NOT EXISTS idx_debts_due_date ON public.debts_receivables (due_date ASC);
CREATE INDEX IF NOT EXISTS idx_debts_status ON public.debts_receivables (status);
CREATE INDEX IF NOT EXISTS idx_ledger_account_recorded ON public.ledger_entries (account_id, recorded_at DESC);

-- ============================================================================
-- HELPER FUNCTION: Ambil role user aktif saat ini
-- ============================================================================
CREATE OR REPLACE FUNCTION public.current_user_role()
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn_role$
  SELECT role FROM public.profiles WHERE id = auth.uid() AND is_active = true LIMIT 1;
$fn_role$;

-- ============================================================================
-- RPC: Daftar pilihan akun untuk Staf (tanpa saldo perusahaan)
-- ============================================================================
DROP FUNCTION IF EXISTS public.rpc_list_account_options();
CREATE OR REPLACE FUNCTION public.rpc_list_account_options()
RETURNS TABLE (
  id uuid,
  name text,
  type text,
  account_number text,
  is_petty_cash boolean
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn_acc$
BEGIN
  IF auth.uid() IS NULL OR public.current_user_role() IS NULL THEN
    RAISE EXCEPTION 'Akses ditolak: pengguna tidak terautentikasi atau nonaktif.';
  END IF;

  RETURN QUERY
  SELECT a.id, a.name, a.type, a.account_number, a.is_petty_cash
  FROM public.accounts a
  ORDER BY a.is_petty_cash DESC, a.name ASC;
END;
$fn_acc$;

-- ============================================================================
-- TRIGGER: Approval, Auto-Ledger, Reimbursement Auto-Utang, dan Resubmit
-- ============================================================================
CREATE OR REPLACE FUNCTION public.fn_handle_transaction_workflow()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn_trx$
DECLARE
  v_actor_role text;
  v_account_balance numeric;
  v_new_balance numeric;
  v_entry_type text;
  v_submitter_name text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF COALESCE(current_setting('app.trusted_settle_insert', true), '') <> 'on' THEN
      NEW.status := 'pending';
      NEW.approved_by := NULL;
      NEW.approved_at := NULL;
      NEW.rejection_note := NULL;
    END IF;
    IF NEW.transaction_code IS NULL OR length(trim(NEW.transaction_code)) = 0 THEN
      NEW.transaction_code := 'TRX-' || to_char(now(), 'YYYYMMDD') || '-' || upper(substring(NEW.id::text, 1, 6));
    END IF;
    IF NEW.base_amount IS NULL THEN
      NEW.base_amount := NEW.amount;
    END IF;
    IF NEW.funding_source = 'reimbursement' AND NEW.reimbursement_status IS NULL THEN
      NEW.reimbursement_status := 'unpaid';
    END IF;
    RETURN NEW;
  END IF;

  NEW.updated_at := now();
  v_actor_role := public.current_user_role();
  IF v_actor_role IS NULL THEN
    RAISE EXCEPTION 'Akses ditolak: akun Anda tidak aktif atau belum terautentikasi.';
  END IF;

  -- Kasus 1: Resubmit (rejected -> pending)
  IF OLD.status = 'rejected' AND NEW.status = 'pending' THEN
    IF auth.uid() <> OLD.user_id AND v_actor_role NOT IN ('finance', 'admin') THEN
      RAISE EXCEPTION 'Akses ditolak: hanya pengaju atau Finance yang dapat mengajukan ulang transaksi ini.';
    END IF;
    NEW.rejection_note := NULL;
    NEW.approved_by := NULL;
    NEW.approved_at := NULL;
    NEW.resubmitted_count := COALESCE(OLD.resubmitted_count, 0) + 1;
    IF NEW.funding_source = 'reimbursement' THEN
      NEW.reimbursement_status := 'unpaid';
    ELSE
      NEW.reimbursement_status := NULL;
    END IF;
    RETURN NEW;
  END IF;

  -- Kasus 2: Approval (pending -> approved)
  IF OLD.status = 'pending' AND NEW.status = 'approved' THEN
    IF v_actor_role NOT IN ('manager', 'finance') THEN
      RAISE EXCEPTION 'Akses ditolak: hanya Manager atau Finance yang dapat menyetujui transaksi.';
    END IF;

    IF v_actor_role = 'finance' AND NEW.amount > 5000000 THEN
      RAISE EXCEPTION 'Transaksi di atas Rp 5.000.000 memerlukan persetujuan Manager.';
    END IF;

    IF v_actor_role = 'finance' AND auth.uid() = OLD.user_id THEN
      RAISE EXCEPTION 'Anda tidak dapat menyetujui transaksi milik sendiri.';
    END IF;

    NEW.approved_by := auth.uid();
    NEW.approved_at := now();
    NEW.rejection_note := NULL;

    IF NEW.funding_source = 'reimbursement' AND NEW.type = 'expense' THEN
      NEW.reimbursement_status := 'unpaid';
      v_submitter_name := (SELECT full_name FROM public.profiles WHERE id = NEW.user_id);

      INSERT INTO public.debts_receivables (
        type, party_name, invoice_number, amount, paid_amount, due_date,
        status, notes, linked_transaction_id, created_by, is_reimbursement, employee_id
      ) VALUES (
        'utang',
        'Reimbursement - ' || COALESCE(v_submitter_name, 'Karyawan'),
        NEW.transaction_code,
        NEW.amount,
        0,
        (CURRENT_DATE + INTERVAL '7 days')::date,
        'unpaid',
        'Reimbursement otomatis: ' || NEW.description,
        NEW.id,
        auth.uid(),
        true,
        NEW.user_id
      );
    ELSE
      PERFORM 1 FROM public.accounts WHERE id = NEW.account_id FOR UPDATE;
      IF NOT FOUND THEN
        RAISE EXCEPTION 'Akun kas/bank tidak ditemukan.';
      END IF;
      v_account_balance := (SELECT balance FROM public.accounts WHERE id = NEW.account_id);

      IF NEW.type = 'income' THEN
        v_new_balance := v_account_balance + NEW.amount;
        v_entry_type := 'credit';
      ELSE
        IF v_account_balance < NEW.amount THEN
          RAISE EXCEPTION 'Saldo akun tidak mencukupi untuk menyetujui pengeluaran ini.';
        END IF;
        v_new_balance := v_account_balance - NEW.amount;
        v_entry_type := 'debit';
      END IF;

      UPDATE public.accounts
      SET balance = v_new_balance
      WHERE id = NEW.account_id;

      INSERT INTO public.ledger_entries (
        transaction_id, account_id, entry_type, amount, balance_after
      ) VALUES (
        NEW.id, NEW.account_id, v_entry_type, NEW.amount, v_new_balance
      )
      ON CONFLICT (transaction_id) DO NOTHING;
    END IF;

    RETURN NEW;
  END IF;

  -- Kasus 3: Rejection (pending -> rejected)
  IF OLD.status = 'pending' AND NEW.status = 'rejected' THEN
    IF v_actor_role NOT IN ('manager', 'finance') THEN
      RAISE EXCEPTION 'Akses ditolak: hanya Manager atau Finance yang dapat menolak transaksi.';
    END IF;
    IF v_actor_role = 'finance' AND NEW.amount > 5000000 THEN
      RAISE EXCEPTION 'Transaksi di atas Rp 5.000.000 memerlukan persetujuan Manager.';
    END IF;
    IF v_actor_role = 'finance' AND auth.uid() = OLD.user_id THEN
      RAISE EXCEPTION 'Anda tidak dapat menolak transaksi milik sendiri.';
    END IF;
    IF NEW.rejection_note IS NULL OR length(trim(NEW.rejection_note)) = 0 THEN
      RAISE EXCEPTION 'Alasan penolakan wajib diisi.';
    END IF;
    NEW.approved_by := auth.uid();
    NEW.approved_at := now();
    RETURN NEW;
  END IF;

  -- Cegah perubahan data finansial/status pada transaksi yang sudah disetujui
  IF OLD.status = 'approved' THEN
    IF NEW.status <> 'approved'
       OR NEW.amount <> OLD.amount
       OR NEW.type <> OLD.type
       OR NEW.account_id <> OLD.account_id THEN
      RAISE EXCEPTION 'Transaksi yang sudah berstatus disetujui tidak dapat diubah lagi.';
    END IF;
  END IF;

  RETURN NEW;
END;
$fn_trx$;

DROP TRIGGER IF EXISTS trg_transaction_approval ON public.transactions;
DROP TRIGGER IF EXISTS trg_transactions_workflow ON public.transactions;
CREATE TRIGGER trg_transactions_workflow
BEFORE INSERT OR UPDATE ON public.transactions
FOR EACH ROW
EXECUTE FUNCTION public.fn_handle_transaction_workflow();

-- ============================================================================
-- RPC: Pelunasan Utang / Piutang / Reimbursement (otomatis wajib Manager > Rp 5 jt)
-- ============================================================================
DROP FUNCTION IF EXISTS public.rpc_settle_debt(uuid, uuid);
DROP FUNCTION IF EXISTS public.rpc_settle_debt(uuid, uuid, uuid);
DROP FUNCTION IF EXISTS public.rpc_settle_debt(uuid, uuid, numeric, text);
CREATE OR REPLACE FUNCTION public.rpc_settle_debt(
  p_debt_id uuid,
  p_account_id uuid,
  p_payment_amount numeric DEFAULT NULL,
  p_payment_proof_url text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn_settle$
DECLARE
  v_debt public.debts_receivables%ROWTYPE;
  v_role text;
  v_pay numeric;
  v_remaining numeric;
  v_new_paid numeric;
  v_new_status text;
  v_trx_type text;
  v_cat_id uuid;
  v_account_balance numeric;
  v_new_balance numeric;
  v_trx_id uuid;
BEGIN
  v_role := public.current_user_role();
  IF v_role IS NULL OR v_role NOT IN ('finance', 'manager') THEN
    RAISE EXCEPTION 'Akses ditolak: hanya Finance atau Manager aktif yang dapat melunasi tagihan.';
  END IF;

  FOR v_debt IN
    SELECT * FROM public.debts_receivables WHERE id = p_debt_id FOR UPDATE
  LOOP
    EXIT;
  END LOOP;

  IF v_debt.id IS NULL THEN
    RAISE EXCEPTION 'Data tagihan tidak ditemukan.';
  END IF;

  IF v_debt.status = 'paid' THEN
    RAISE EXCEPTION 'Tagihan ini sudah berstatus lunas.';
  END IF;

  v_remaining := v_debt.amount - COALESCE(v_debt.paid_amount, 0);
  v_pay := COALESCE(p_payment_amount, v_remaining);
  IF v_pay <= 0 OR v_pay > v_remaining THEN
    RAISE EXCEPTION 'Nominal pembayaran tidak valid (sisa tagihan: %).', v_remaining;
  END IF;

  IF v_debt.type = 'utang' AND v_role = 'finance' AND v_pay > 5000000 THEN
    RAISE EXCEPTION 'Pembayaran utang di atas Rp 5.000.000 memerlukan persetujuan Manager.';
  END IF;

  v_trx_type := CASE WHEN v_debt.type = 'piutang' THEN 'income' ELSE 'expense' END;

  v_cat_id := (
    SELECT id
    FROM public.categories
    WHERE type = v_trx_type
    ORDER BY created_at ASC
    LIMIT 1
  );

  IF v_cat_id IS NULL THEN
    RAISE EXCEPTION 'Belum ada kategori transaksi untuk tipe %.', v_trx_type;
  END IF;

  PERFORM 1 FROM public.accounts WHERE id = p_account_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Akun kas/bank tidak ditemukan.';
  END IF;

  v_account_balance := (SELECT balance FROM public.accounts WHERE id = p_account_id);
  IF v_trx_type = 'expense' AND v_account_balance < v_pay THEN
    RAISE EXCEPTION 'Saldo akun tidak mencukupi untuk pembayaran ini.';
  END IF;

  v_new_balance := CASE
    WHEN v_trx_type = 'income' THEN v_account_balance + v_pay
    ELSE v_account_balance - v_pay
  END;

  UPDATE public.accounts SET balance = v_new_balance WHERE id = p_account_id;

  PERFORM set_config('app.trusted_settle_insert', 'on', true);

  INSERT INTO public.transactions (
    user_id, account_id, category_id, type, amount, base_amount,
    description, receipt_url, status, approved_by, approved_at, funding_source
  ) VALUES (
    auth.uid(),
    p_account_id,
    v_cat_id,
    v_trx_type,
    v_pay,
    v_pay,
    CASE
      WHEN v_debt.is_reimbursement THEN 'Pembayaran ' || v_debt.party_name
      WHEN v_debt.type = 'piutang' THEN 'Pelunasan Piutang - ' || v_debt.party_name
      ELSE 'Pembayaran Utang - ' || v_debt.party_name
    END,
    COALESCE(p_payment_proof_url, v_debt.payment_proof_url),
    'approved',
    auth.uid(),
    now(),
    'company_cash'
  )
  RETURNING id INTO v_trx_id;

  INSERT INTO public.ledger_entries (
    transaction_id, account_id, entry_type, amount, balance_after
  ) VALUES (
    v_trx_id,
    p_account_id,
    CASE WHEN v_trx_type = 'income' THEN 'credit' ELSE 'debit' END,
    v_pay,
    v_new_balance
  );

  v_new_paid := COALESCE(v_debt.paid_amount, 0) + v_pay;
  v_new_status := CASE WHEN v_new_paid >= v_debt.amount THEN 'paid' ELSE 'partial' END;

  UPDATE public.debts_receivables
  SET
    paid_amount = v_new_paid,
    status = v_new_status,
    linked_transaction_id = COALESCE(linked_transaction_id, v_trx_id),
    payment_proof_url = COALESCE(p_payment_proof_url, payment_proof_url),
    approval_status = CASE WHEN v_new_status = 'paid' THEN 'approved' ELSE 'none' END,
    requested_account_id = NULL,
    requested_payment_amount = NULL
  WHERE id = p_debt_id;

  IF v_debt.is_reimbursement AND v_new_status = 'paid' AND v_debt.linked_transaction_id IS NOT NULL THEN
    UPDATE public.transactions
    SET reimbursement_status = 'paid'
    WHERE id = v_debt.linked_transaction_id;
  END IF;
END;
$fn_settle$;

-- ============================================================================
-- RPC: Pengajuan & Approval Pembayaran Utang
-- ============================================================================
CREATE OR REPLACE FUNCTION public.rpc_request_debt_payment(
  p_debt_id uuid,
  p_account_id uuid,
  p_payment_amount numeric,
  p_payment_proof_url text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn_req_debt$
DECLARE
  v_role text;
  v_debt public.debts_receivables%ROWTYPE;
  v_remaining numeric;
BEGIN
  v_role := public.current_user_role();
  IF v_role IS NULL OR v_role NOT IN ('finance', 'manager') THEN
    RAISE EXCEPTION 'Akses ditolak.';
  END IF;

  IF p_account_id IS NULL THEN
    RAISE EXCEPTION 'Akun sumber pembayaran wajib dipilih.';
  END IF;

  FOR v_debt IN
    SELECT * FROM public.debts_receivables WHERE id = p_debt_id FOR UPDATE
  LOOP
    EXIT;
  END LOOP;

  IF v_debt.id IS NULL THEN
    RAISE EXCEPTION 'Data tagihan tidak ditemukan.';
  END IF;
  IF v_debt.status = 'paid' THEN
    RAISE EXCEPTION 'Tagihan ini sudah berstatus lunas.';
  END IF;

  v_remaining := v_debt.amount - COALESCE(v_debt.paid_amount, 0);
  IF p_payment_amount IS NULL OR p_payment_amount <= 0 OR p_payment_amount > v_remaining THEN
    RAISE EXCEPTION 'Nominal pembayaran tidak valid (sisa tagihan: %).', v_remaining;
  END IF;

  UPDATE public.debts_receivables
  SET
    approval_status = 'pending',
    requested_account_id = p_account_id,
    requested_payment_amount = p_payment_amount,
    payment_proof_url = COALESCE(p_payment_proof_url, payment_proof_url)
  WHERE id = p_debt_id AND status <> 'paid';
END;
$fn_req_debt$;

CREATE OR REPLACE FUNCTION public.rpc_decide_debt_payment(
  p_debt_id uuid,
  p_approve boolean
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn_dec_debt$
DECLARE
  v_role text;
  v_debt public.debts_receivables%ROWTYPE;
BEGIN
  v_role := public.current_user_role();
  IF v_role IS NULL OR v_role <> 'manager' THEN
    RAISE EXCEPTION 'Akses ditolak: hanya Manager aktif yang dapat menyetujui pembayaran utang.';
  END IF;

  FOR v_debt IN
    SELECT * FROM public.debts_receivables WHERE id = p_debt_id FOR UPDATE
  LOOP
    EXIT;
  END LOOP;

  IF v_debt.id IS NULL THEN
    RAISE EXCEPTION 'Tagihan tidak ditemukan.';
  END IF;

  IF p_approve THEN
    PERFORM public.rpc_settle_debt(
      p_debt_id,
      v_debt.requested_account_id,
      COALESCE(v_debt.requested_payment_amount, v_debt.amount - v_debt.paid_amount),
      v_debt.payment_proof_url
    );
  ELSE
    UPDATE public.debts_receivables
    SET
      approval_status = 'rejected',
      requested_account_id = NULL,
      requested_payment_amount = NULL
    WHERE id = p_debt_id;
  END IF;
END;
$fn_dec_debt$;

-- ============================================================================
-- RPC: Laporan Laba Rugi, Arus Kas, dan Pajak
-- ============================================================================
DROP FUNCTION IF EXISTS public.rpc_profit_loss_summary(timestamp with time zone, timestamp with time zone);
DROP FUNCTION IF EXISTS public.rpc_profit_loss_summary(timestamp with time zone, timestamp with time zone, text);
CREATE OR REPLACE FUNCTION public.rpc_profit_loss_summary(
  p_start timestamp with time zone,
  p_end timestamp with time zone,
  p_cost_center text DEFAULT NULL
)
RETURNS TABLE (
  type text,
  category_name text,
  cost_center text,
  total_amount numeric,
  transaction_count bigint
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn_pl$
DECLARE
  v_role text;
BEGIN
  v_role := public.current_user_role();
  IF v_role IS NULL OR v_role NOT IN ('finance', 'manager', 'admin') THEN
    RAISE EXCEPTION 'Akses ditolak.';
  END IF;

  RETURN QUERY
  SELECT
    t.type,
    COALESCE(c.name, 'Lainnya') AS category_name,
    COALESCE(cc.name, c.cost_center, 'Umum') AS cost_center,
    SUM(t.amount) AS total_amount,
    COUNT(t.id) AS transaction_count
  FROM public.transactions t
  LEFT JOIN public.categories c ON c.id = t.category_id
  LEFT JOIN public.cost_centers cc ON cc.id = t.cost_center_id
  WHERE t.status = 'approved'
    AND t.created_at >= p_start
    AND t.created_at <= p_end
    AND (p_cost_center IS NULL OR p_cost_center = '' OR COALESCE(cc.name, c.cost_center, 'Umum') = p_cost_center)
  GROUP BY t.type, COALESCE(c.name, 'Lainnya'), COALESCE(cc.name, c.cost_center, 'Umum')
  ORDER BY total_amount DESC;
END;
$fn_pl$;

DROP FUNCTION IF EXISTS public.rpc_cash_flow_series(timestamp with time zone, timestamp with time zone);
CREATE OR REPLACE FUNCTION public.rpc_cash_flow_series(
  p_start timestamp with time zone,
  p_end timestamp with time zone
)
RETURNS TABLE (
  bucket_date date,
  cash_in numeric,
  cash_out numeric
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn_cf$
DECLARE
  v_role text;
BEGIN
  v_role := public.current_user_role();
  IF v_role IS NULL OR v_role NOT IN ('finance', 'manager', 'admin') THEN
    RAISE EXCEPTION 'Akses ditolak.';
  END IF;

  RETURN QUERY
  SELECT
    date_trunc('day', l.recorded_at)::date AS bucket_date,
    COALESCE(SUM(CASE WHEN l.entry_type = 'credit' THEN l.amount ELSE 0 END), 0) AS cash_in,
    COALESCE(SUM(CASE WHEN l.entry_type = 'debit' THEN l.amount ELSE 0 END), 0) AS cash_out
  FROM public.ledger_entries l
  WHERE l.recorded_at >= p_start
    AND l.recorded_at <= p_end
  GROUP BY date_trunc('day', l.recorded_at)::date
  ORDER BY bucket_date ASC;
END;
$fn_cf$;

CREATE OR REPLACE FUNCTION public.rpc_tax_summary(
  p_start timestamp with time zone,
  p_end timestamp with time zone
)
RETURNS TABLE (
  ppn_output numeric,
  ppn_input numeric,
  ppn_net numeric,
  pph_total numeric,
  taxable_income_count bigint,
  taxable_expense_count bigint
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn_tax$
DECLARE
  v_role text;
BEGIN
  v_role := public.current_user_role();
  IF v_role IS NULL OR v_role NOT IN ('finance', 'manager', 'admin') THEN
    RAISE EXCEPTION 'Akses ditolak.';
  END IF;

  RETURN QUERY
  SELECT
    COALESCE(SUM(CASE WHEN t.type = 'income' AND t.is_ppn THEN t.ppn_amount ELSE 0 END), 0) AS ppn_output,
    COALESCE(SUM(CASE WHEN t.type = 'expense' AND t.is_ppn THEN t.ppn_amount ELSE 0 END), 0) AS ppn_input,
    COALESCE(SUM(CASE WHEN t.type = 'income' AND t.is_ppn THEN t.ppn_amount ELSE 0 END), 0)
      - COALESCE(SUM(CASE WHEN t.type = 'expense' AND t.is_ppn THEN t.ppn_amount ELSE 0 END), 0) AS ppn_net,
    COALESCE(SUM(CASE WHEN t.is_pph THEN t.pph_amount ELSE 0 END), 0) AS pph_total,
    COUNT(*) FILTER (WHERE t.type = 'income' AND (t.is_ppn OR t.is_pph)) AS taxable_income_count,
    COUNT(*) FILTER (WHERE t.type = 'expense' AND (t.is_ppn OR t.is_pph)) AS taxable_expense_count
  FROM public.transactions t
  WHERE t.status = 'approved'
    AND t.created_at >= p_start
    AND t.created_at <= p_end;
END;
$fn_tax$;

-- ============================================================================
-- RPC: Manajemen User oleh Admin
-- ============================================================================
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;

DROP FUNCTION IF EXISTS public.rpc_admin_reset_user_password(uuid, text);
CREATE OR REPLACE FUNCTION public.rpc_admin_reset_user_password(
  p_target_user_id uuid,
  p_new_password text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $fn_pw$
DECLARE
  v_role text;
BEGIN
  v_role := public.current_user_role();
  IF v_role IS NULL OR v_role <> 'admin' THEN
    RAISE EXCEPTION 'Akses ditolak: hanya Admin aktif yang dapat mengganti kata sandi pengguna.';
  END IF;

  IF p_target_user_id IS NULL THEN
    RAISE EXCEPTION 'Pengguna target tidak valid.';
  END IF;

  IF p_new_password IS NULL OR length(p_new_password) < 8 OR length(p_new_password) > 128 THEN
    RAISE EXCEPTION 'Kata sandi baru wajib 8 hingga 128 karakter.';
  END IF;

  UPDATE auth.users
  SET
    encrypted_password = crypt(p_new_password, gen_salt('bf', 10)),
    updated_at = now()
  WHERE id = p_target_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Akun pengguna tidak ditemukan di sistem autentikasi.';
  END IF;

  BEGIN
    INSERT INTO public.audit_logs (actor_id, action, target_table, target_id, details)
    VALUES (
      auth.uid(),
      'UPDATE',
      'profiles',
      p_target_user_id,
      jsonb_build_object('event', 'admin_password_reset')
    );
  EXCEPTION WHEN OTHERS THEN
    NULL;
  END;
END;
$fn_pw$;

DROP FUNCTION IF EXISTS public.rpc_admin_update_user_access(uuid, text, boolean);
CREATE OR REPLACE FUNCTION public.rpc_admin_update_user_access(
  p_target_user_id uuid,
  p_role text,
  p_is_active boolean
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn_uacc$
DECLARE
  v_role text;
BEGIN
  v_role := public.current_user_role();
  IF v_role IS NULL OR v_role <> 'admin' THEN
    RAISE EXCEPTION 'Akses ditolak: hanya Admin aktif yang dapat mengubah hak akses pengguna.';
  END IF;

  IF p_target_user_id IS NULL THEN
    RAISE EXCEPTION 'Pengguna target tidak valid.';
  END IF;

  IF p_target_user_id = auth.uid() THEN
    RAISE EXCEPTION 'Anda tidak dapat mengubah peran atau menonaktifkan akun Admin sendiri.';
  END IF;

  IF p_role NOT IN ('staf', 'finance', 'manager', 'admin') THEN
    RAISE EXCEPTION 'Peran pengguna tidak valid.';
  END IF;

  UPDATE public.profiles
  SET
    role = p_role,
    is_active = p_is_active
  WHERE id = p_target_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Profil pengguna tidak ditemukan.';
  END IF;
END;
$fn_uacc$;

-- Batasi hak eksekusi seluruh RPC hanya untuk pengguna terautentikasi
REVOKE ALL ON FUNCTION public.current_user_role() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.current_user_role() TO authenticated;

REVOKE ALL ON FUNCTION public.rpc_list_account_options() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rpc_list_account_options() TO authenticated;

REVOKE ALL ON FUNCTION public.rpc_settle_debt(uuid, uuid, numeric, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rpc_settle_debt(uuid, uuid, numeric, text) TO authenticated;

REVOKE ALL ON FUNCTION public.rpc_request_debt_payment(uuid, uuid, numeric, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rpc_request_debt_payment(uuid, uuid, numeric, text) TO authenticated;

REVOKE ALL ON FUNCTION public.rpc_decide_debt_payment(uuid, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rpc_decide_debt_payment(uuid, boolean) TO authenticated;

REVOKE ALL ON FUNCTION public.rpc_profit_loss_summary(timestamp with time zone, timestamp with time zone, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rpc_profit_loss_summary(timestamp with time zone, timestamp with time zone, text) TO authenticated;

REVOKE ALL ON FUNCTION public.rpc_cash_flow_series(timestamp with time zone, timestamp with time zone) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rpc_cash_flow_series(timestamp with time zone, timestamp with time zone) TO authenticated;

REVOKE ALL ON FUNCTION public.rpc_tax_summary(timestamp with time zone, timestamp with time zone) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rpc_tax_summary(timestamp with time zone, timestamp with time zone) TO authenticated;

REVOKE ALL ON FUNCTION public.rpc_admin_reset_user_password(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rpc_admin_reset_user_password(uuid, text) TO authenticated;

REVOKE ALL ON FUNCTION public.rpc_admin_update_user_access(uuid, text, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rpc_admin_update_user_access(uuid, text, boolean) TO authenticated;

-- ============================================================================
-- RLS POLICIES (RBAC Matrix: Staf, Finance, Manager, Admin)
-- ============================================================================
DROP POLICY IF EXISTS "cost_centers_read_all" ON public.cost_centers;
CREATE POLICY "cost_centers_read_all" ON public.cost_centers
  FOR SELECT TO authenticated USING (true);

DROP POLICY IF EXISTS "cost_centers_manage_admin_finance" ON public.cost_centers;
CREATE POLICY "cost_centers_manage_admin_finance" ON public.cost_centers
  FOR ALL TO authenticated
  USING (public.current_user_role() IN ('admin', 'finance'))
  WITH CHECK (public.current_user_role() IN ('admin', 'finance'));

DROP POLICY IF EXISTS "accounts_select_finance_manager_admin" ON public.accounts;
CREATE POLICY "accounts_select_finance_manager_admin" ON public.accounts
  FOR SELECT TO authenticated
  USING (public.current_user_role() IN ('finance', 'manager', 'admin'));

DROP POLICY IF EXISTS "accounts_manage_admin" ON public.accounts;
CREATE POLICY "accounts_manage_admin" ON public.accounts
  FOR ALL TO authenticated
  USING (public.current_user_role() = 'admin')
  WITH CHECK (public.current_user_role() = 'admin');

DROP POLICY IF EXISTS "categories_manage_admin_finance" ON public.categories;
CREATE POLICY "categories_manage_admin_finance" ON public.categories
  FOR ALL TO authenticated
  USING (public.current_user_role() IN ('admin', 'finance'))
  WITH CHECK (public.current_user_role() IN ('admin', 'finance'));

DROP POLICY IF EXISTS "profiles_select_admin_manager_finance" ON public.profiles;
CREATE POLICY "profiles_select_admin_manager_finance" ON public.profiles
  FOR SELECT TO authenticated
  USING (
    id = auth.uid()
    OR public.current_user_role() IN ('admin', 'manager', 'finance')
  );

DROP POLICY IF EXISTS "profiles_update_admin" ON public.profiles;
CREATE POLICY "profiles_update_admin" ON public.profiles
  FOR UPDATE TO authenticated
  USING (public.current_user_role() = 'admin' AND id <> auth.uid())
  WITH CHECK (public.current_user_role() = 'admin' AND id <> auth.uid());

DROP POLICY IF EXISTS "transactions_select_admin" ON public.transactions;
CREATE POLICY "transactions_select_admin" ON public.transactions
  FOR SELECT TO authenticated
  USING (public.current_user_role() = 'admin');

DROP POLICY IF EXISTS "transactions_resubmit_own" ON public.transactions;
CREATE POLICY "transactions_resubmit_own" ON public.transactions
  FOR UPDATE TO authenticated
  USING (user_id = auth.uid() AND status = 'rejected')
  WITH CHECK (user_id = auth.uid() AND status = 'pending');

DROP POLICY IF EXISTS "transactions_update_pending_finance" ON public.transactions;
CREATE POLICY "transactions_update_pending_finance" ON public.transactions
  FOR UPDATE TO authenticated
  USING (public.current_user_role() = 'finance' AND status = 'pending')
  WITH CHECK (public.current_user_role() = 'finance');

DROP POLICY IF EXISTS "transactions_delete_pending_finance" ON public.transactions;
CREATE POLICY "transactions_delete_pending_finance" ON public.transactions
  FOR DELETE TO authenticated
  USING (public.current_user_role() = 'finance' AND status = 'pending');

DO $drop_debt_sel$
DECLARE
  p record;
BEGIN
  FOR p IN
    SELECT policyname
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'debts_receivables'
      AND cmd = 'SELECT'
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.debts_receivables;', p.policyname);
  END LOOP;
END;
$drop_debt_sel$;

CREATE POLICY "debts_select_by_role" ON public.debts_receivables
  FOR SELECT TO authenticated
  USING (
    public.current_user_role() IN ('finance', 'manager', 'admin')
    OR employee_id = auth.uid()
    OR created_by = auth.uid()
  );

DROP POLICY IF EXISTS "ledger_select_finance_manager_admin" ON public.ledger_entries;
CREATE POLICY "ledger_select_finance_manager_admin" ON public.ledger_entries
  FOR SELECT TO authenticated
  USING (public.current_user_role() IN ('finance', 'manager', 'admin'));

-- ============================================================================
-- AUDIT LOG OTOMATIS
-- ============================================================================
CREATE INDEX IF NOT EXISTS idx_audit_logs_created_at ON public.audit_logs (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_audit_logs_table_action ON public.audit_logs (target_table, action);

DROP POLICY IF EXISTS "audit_logs_select_admin_finance_manager" ON public.audit_logs;
CREATE POLICY "audit_logs_select_admin_finance_manager" ON public.audit_logs
  FOR SELECT TO authenticated
  USING (public.current_user_role() IN ('admin', 'finance', 'manager'));

CREATE OR REPLACE FUNCTION public.fn_record_audit_log()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn_audit$
DECLARE
  v_row jsonb;
  v_old jsonb;
  v_target_id uuid;
  v_details jsonb := '{}'::jsonb;
BEGIN
  IF TG_OP = 'DELETE' THEN
    v_row := to_jsonb(OLD);
    v_target_id := OLD.id;
  ELSE
    v_row := to_jsonb(NEW);
    v_target_id := NEW.id;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    v_old := to_jsonb(OLD);
  END IF;

  IF TG_TABLE_NAME = 'transactions' THEN
    v_details := jsonb_strip_nulls(jsonb_build_object(
      'transaction_code', v_row->'transaction_code',
      'description', v_row->'description',
      'type', v_row->'type',
      'amount', v_row->'amount',
      'funding_source', v_row->'funding_source',
      'old_status', CASE WHEN v_old IS NOT NULL THEN v_old->'status' ELSE NULL END,
      'status', v_row->'status',
      'rejection_note', v_row->'rejection_note'
    ));
  ELSIF TG_TABLE_NAME = 'debts_receivables' THEN
    v_details := jsonb_strip_nulls(jsonb_build_object(
      'party_name', v_row->'party_name',
      'invoice_number', v_row->'invoice_number',
      'type', v_row->'type',
      'amount', v_row->'amount',
      'paid_amount', v_row->'paid_amount',
      'status', v_row->'status',
      'approval_status', v_row->'approval_status',
      'is_reimbursement', v_row->'is_reimbursement'
    ));
  ELSIF TG_TABLE_NAME = 'accounts' THEN
    v_details := jsonb_strip_nulls(jsonb_build_object(
      'name', v_row->'name',
      'type', v_row->'type',
      'is_petty_cash', v_row->'is_petty_cash',
      'old_balance', CASE WHEN v_old IS NOT NULL THEN v_old->'balance' ELSE NULL END,
      'balance', v_row->'balance'
    ));
  ELSIF TG_TABLE_NAME = 'categories' THEN
    v_details := jsonb_strip_nulls(jsonb_build_object(
      'name', v_row->'name',
      'type', v_row->'type',
      'cost_center', v_row->'cost_center'
    ));
  ELSIF TG_TABLE_NAME = 'cost_centers' THEN
    v_details := jsonb_strip_nulls(jsonb_build_object(
      'code', v_row->'code',
      'name', v_row->'name'
    ));
  ELSIF TG_TABLE_NAME = 'profiles' THEN
    v_details := jsonb_strip_nulls(jsonb_build_object(
      'full_name', v_row->'full_name',
      'old_role', CASE WHEN v_old IS NOT NULL THEN v_old->'role' ELSE NULL END,
      'role', v_row->'role',
      'is_active', v_row->'is_active'
    ));
  END IF;

  BEGIN
    INSERT INTO public.audit_logs (actor_id, action, target_table, target_id, details)
    VALUES (auth.uid(), TG_OP, TG_TABLE_NAME, v_target_id, v_details);
  EXCEPTION WHEN OTHERS THEN
    NULL;
  END;

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$fn_audit$;

DROP TRIGGER IF EXISTS trg_audit_transactions ON public.transactions;
CREATE TRIGGER trg_audit_transactions
AFTER INSERT OR UPDATE OR DELETE ON public.transactions
FOR EACH ROW EXECUTE FUNCTION public.fn_record_audit_log();

DROP TRIGGER IF EXISTS trg_audit_debts ON public.debts_receivables;
CREATE TRIGGER trg_audit_debts
AFTER INSERT OR UPDATE OR DELETE ON public.debts_receivables
FOR EACH ROW EXECUTE FUNCTION public.fn_record_audit_log();

DROP TRIGGER IF EXISTS trg_audit_accounts ON public.accounts;
CREATE TRIGGER trg_audit_accounts
AFTER INSERT OR UPDATE OR DELETE ON public.accounts
FOR EACH ROW EXECUTE FUNCTION public.fn_record_audit_log();

DROP TRIGGER IF EXISTS trg_audit_categories ON public.categories;
CREATE TRIGGER trg_audit_categories
AFTER INSERT OR UPDATE OR DELETE ON public.categories
FOR EACH ROW EXECUTE FUNCTION public.fn_record_audit_log();

DROP TRIGGER IF EXISTS trg_audit_cost_centers ON public.cost_centers;
CREATE TRIGGER trg_audit_cost_centers
AFTER INSERT OR UPDATE OR DELETE ON public.cost_centers
FOR EACH ROW EXECUTE FUNCTION public.fn_record_audit_log();

DROP TRIGGER IF EXISTS trg_audit_profiles ON public.profiles;
CREATE TRIGGER trg_audit_profiles
AFTER INSERT OR UPDATE OR DELETE ON public.profiles
FOR EACH ROW EXECUTE FUNCTION public.fn_record_audit_log();
