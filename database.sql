-- WARNING: This schema is for context only and reflects the full CompTing schema
-- after running supabase_migration.sql in Supabase SQL Editor.

CREATE TABLE public.profiles (
  id uuid NOT NULL,
  full_name text NOT NULL,
  email text,
  role text NOT NULL DEFAULT 'staf'::text CHECK (role = ANY (ARRAY['staf'::text, 'finance'::text, 'manager'::text, 'admin'::text])),
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT profiles_pkey PRIMARY KEY (id),
  CONSTRAINT profiles_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id)
);

CREATE TABLE public.cost_centers (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  code text NOT NULL UNIQUE,
  name text NOT NULL,
  description text,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT cost_centers_pkey PRIMARY KEY (id)
);

CREATE TABLE public.accounts (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  name text NOT NULL UNIQUE,
  type text NOT NULL CHECK (type = ANY (ARRAY['kas'::text, 'bank'::text, 'ewallet'::text])),
  account_number text,
  is_petty_cash boolean NOT NULL DEFAULT false,
  balance numeric NOT NULL DEFAULT 0,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT accounts_pkey PRIMARY KEY (id)
);

CREATE TABLE public.categories (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  name text NOT NULL,
  type text NOT NULL CHECK (type = ANY (ARRAY['income'::text, 'expense'::text])),
  cost_center text NOT NULL DEFAULT 'Umum'::text,
  cost_center_id uuid,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT categories_pkey PRIMARY KEY (id),
  CONSTRAINT categories_cost_center_id_fkey FOREIGN KEY (cost_center_id) REFERENCES public.cost_centers(id)
);

CREATE TABLE public.transactions (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  transaction_code text,
  user_id uuid NOT NULL,
  account_id uuid NOT NULL,
  category_id uuid NOT NULL,
  cost_center_id uuid,
  type text NOT NULL CHECK (type = ANY (ARRAY['income'::text, 'expense'::text])),
  amount numeric NOT NULL CHECK (amount > 0::numeric),
  base_amount numeric,
  is_ppn boolean NOT NULL DEFAULT false,
  ppn_rate numeric NOT NULL DEFAULT 11,
  ppn_amount numeric NOT NULL DEFAULT 0,
  is_pph boolean NOT NULL DEFAULT false,
  pph_rate numeric NOT NULL DEFAULT 2,
  pph_amount numeric NOT NULL DEFAULT 0,
  funding_source text NOT NULL DEFAULT 'company_cash'::text CHECK (funding_source = ANY (ARRAY['company_cash'::text, 'petty_cash'::text, 'reimbursement'::text])),
  reimbursement_status text CHECK (reimbursement_status IS NULL OR reimbursement_status = ANY (ARRAY['unpaid'::text, 'paid'::text])),
  transaction_date date NOT NULL DEFAULT CURRENT_DATE,
  description text NOT NULL CHECK (length(TRIM(BOTH FROM description)) > 0),
  receipt_url text,
  status text NOT NULL DEFAULT 'pending'::text CHECK (status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text])),
  rejection_note text,
  resubmitted_count integer NOT NULL DEFAULT 0,
  approved_by uuid,
  approved_at timestamp with time zone,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  updated_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT transactions_pkey PRIMARY KEY (id),
  CONSTRAINT transactions_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id),
  CONSTRAINT transactions_account_id_fkey FOREIGN KEY (account_id) REFERENCES public.accounts(id),
  CONSTRAINT transactions_category_id_fkey FOREIGN KEY (category_id) REFERENCES public.categories(id),
  CONSTRAINT transactions_cost_center_id_fkey FOREIGN KEY (cost_center_id) REFERENCES public.cost_centers(id),
  CONSTRAINT transactions_approved_by_fkey FOREIGN KEY (approved_by) REFERENCES public.profiles(id)
);

CREATE TABLE public.debts_receivables (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  type text NOT NULL CHECK (type = ANY (ARRAY['utang'::text, 'piutang'::text])),
  party_name text NOT NULL CHECK (length(TRIM(BOTH FROM party_name)) > 0),
  invoice_number text,
  amount numeric NOT NULL CHECK (amount > 0::numeric),
  paid_amount numeric NOT NULL DEFAULT 0 CHECK (paid_amount >= 0::numeric),
  due_date date NOT NULL,
  status text NOT NULL DEFAULT 'unpaid'::text CHECK (status = ANY (ARRAY['unpaid'::text, 'partial'::text, 'paid'::text])),
  notes text,
  is_reimbursement boolean NOT NULL DEFAULT false,
  employee_id uuid,
  payment_proof_url text,
  approval_status text NOT NULL DEFAULT 'none'::text CHECK (approval_status = ANY (ARRAY['none'::text, 'pending'::text, 'approved'::text, 'rejected'::text])),
  requested_account_id uuid,
  requested_payment_amount numeric,
  linked_transaction_id uuid,
  created_by uuid,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT debts_receivables_pkey PRIMARY KEY (id),
  CONSTRAINT debts_linked_transaction_fkey FOREIGN KEY (linked_transaction_id) REFERENCES public.transactions(id),
  CONSTRAINT debts_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.profiles(id),
  CONSTRAINT debts_employee_id_fkey FOREIGN KEY (employee_id) REFERENCES public.profiles(id),
  CONSTRAINT debts_requested_account_fkey FOREIGN KEY (requested_account_id) REFERENCES public.accounts(id)
);

CREATE TABLE public.ledger_entries (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  transaction_id uuid NOT NULL UNIQUE,
  account_id uuid NOT NULL,
  entry_type text NOT NULL CHECK (entry_type = ANY (ARRAY['credit'::text, 'debit'::text])),
  amount numeric NOT NULL CHECK (amount > 0::numeric),
  balance_after numeric NOT NULL,
  recorded_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT ledger_entries_pkey PRIMARY KEY (id),
  CONSTRAINT ledger_transaction_fkey FOREIGN KEY (transaction_id) REFERENCES public.transactions(id),
  CONSTRAINT ledger_account_fkey FOREIGN KEY (account_id) REFERENCES public.accounts(id)
);

CREATE TABLE public.audit_logs (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  actor_id uuid,
  action text NOT NULL CHECK (action = ANY (ARRAY['INSERT'::text, 'UPDATE'::text, 'DELETE'::text])),
  target_table text NOT NULL,
  target_id uuid NOT NULL,
  details jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT audit_logs_pkey PRIMARY KEY (id),
  CONSTRAINT audit_logs_actor_id_fkey FOREIGN KEY (actor_id) REFERENCES public.profiles(id)
);
