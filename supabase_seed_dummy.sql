-- ============================================================================
-- CompTing - Data Dummy untuk Tabel & Fitur Baru (Aman dijalankan berulang)
-- Jalankan file ini SETELAH supabase_migration.sql berhasil dijalankan.
-- ============================================================================

-- 1. COST CENTERS (Divisi / Proyek)
INSERT INTO public.cost_centers (code, name, description)
VALUES
  ('UMM', 'Umum', 'Biaya dan pendapatan operasional umum perusahaan'),
  ('OPS', 'Operasional Pusat', 'Biaya harian operasional kantor, logistik, dan lapangan'),
  ('MKT', 'Marketing', 'Iklan digital, kampanye promosi, dan akuisisi pelanggan'),
  ('PRJ', 'Proyek Klien A', 'Pendapatan dan biaya khusus pengerjaan proyek klien'),
  ('HRD', 'SDM & Umum', 'Pelatihan karyawan, rekrutmen, dan kesejahteraan tim')
ON CONFLICT (code) DO UPDATE
SET
  name = EXCLUDED.name,
  description = EXCLUDED.description;

-- 2. ACCOUNTS (Kas & Bank, termasuk Kas Kecil / Petty Cash & E-Wallet)
INSERT INTO public.accounts (name, type, account_number, is_petty_cash, balance)
VALUES
  ('Kas Kecil Operasional', 'kas', 'PC-001', true, 7500000),
  ('Kas Kecil Lapangan', 'kas', 'PC-002', true, 3500000),
  ('Bank BCA Giro Perusahaan', 'bank', '8820-4411-90', false, 145000000),
  ('Bank Mandiri Operasional', 'bank', '1310-0098-4421', false, 62500000),
  ('OVO / GoPay Operasional', 'ewallet', '0812-9000-4411', false, 6800000)
ON CONFLICT (name) DO UPDATE
SET
  account_number = COALESCE(public.accounts.account_number, EXCLUDED.account_number),
  is_petty_cash = EXCLUDED.is_petty_cash;

-- Lengkapi nomor rekening akun lama jika masih kosong
UPDATE public.accounts
SET account_number = 'ACC-' || upper(substring(id::text, 1, 6))
WHERE account_number IS NULL;

-- 3. CATEGORIES (Pemasukan & Pengeluaran + relasi cost_center_id)
DO $seed_cat$
DECLARE
  v_cc_umm uuid;
  v_cc_ops uuid;
  v_cc_mkt uuid;
  v_cc_prj uuid;
  v_cc_hrd uuid;
BEGIN
  SELECT id INTO v_cc_umm FROM public.cost_centers WHERE code = 'UMM' LIMIT 1;
  SELECT id INTO v_cc_ops FROM public.cost_centers WHERE code = 'OPS' LIMIT 1;
  SELECT id INTO v_cc_mkt FROM public.cost_centers WHERE code = 'MKT' LIMIT 1;
  SELECT id INTO v_cc_prj FROM public.cost_centers WHERE code = 'PRJ' LIMIT 1;
  SELECT id INTO v_cc_hrd FROM public.cost_centers WHERE code = 'HRD' LIMIT 1;

  -- Tambahkan kategori baru jika belum ada
  IF NOT EXISTS (SELECT 1 FROM public.categories WHERE name = 'Penjualan B2B (Kena PPN)') THEN
    INSERT INTO public.categories (name, type, cost_center, cost_center_id)
    VALUES ('Penjualan B2B (Kena PPN)', 'income', 'Proyek Klien A', v_cc_prj);
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.categories WHERE name = 'Pendapatan Jasa Implementasi') THEN
    INSERT INTO public.categories (name, type, cost_center, cost_center_id)
    VALUES ('Pendapatan Jasa Implementasi', 'income', 'Operasional Pusat', v_cc_ops);
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.categories WHERE name = 'BBM & Transportasi Lapangan') THEN
    INSERT INTO public.categories (name, type, cost_center, cost_center_id)
    VALUES ('BBM & Transportasi Lapangan', 'expense', 'Operasional Pusat', v_cc_ops);
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.categories WHERE name = 'ATK & Kebutuhan Kas Kecil') THEN
    INSERT INTO public.categories (name, type, cost_center, cost_center_id)
    VALUES ('ATK & Kebutuhan Kas Kecil', 'expense', 'Umum', v_cc_umm);
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.categories WHERE name = 'Jasa Vendor & Konsultan (PPh 23)') THEN
    INSERT INTO public.categories (name, type, cost_center, cost_center_id)
    VALUES ('Jasa Vendor & Konsultan (PPh 23)', 'expense', 'Proyek Klien A', v_cc_prj);
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.categories WHERE name = 'Iklan Digital & Promosi') THEN
    INSERT INTO public.categories (name, type, cost_center, cost_center_id)
    VALUES ('Iklan Digital & Promosi', 'expense', 'Marketing', v_cc_mkt);
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.categories WHERE name = 'Konsumsi & Perjalanan Dinas') THEN
    INSERT INTO public.categories (name, type, cost_center, cost_center_id)
    VALUES ('Konsumsi & Perjalanan Dinas', 'expense', 'SDM & Umum', v_cc_hrd);
  END IF;

  -- Hubungkan kategori lama yang belum memiliki cost_center_id
  UPDATE public.categories
  SET cost_center_id = COALESCE(cost_center_id, v_cc_umm)
  WHERE cost_center_id IS NULL;
END;
$seed_cat$;

-- 4. TRANSAKSI DUMMY (PPN/PPh, Kas Kecil, Reimbursement, Pending, & Rejected untuk Resubmit)
--    + LEDGER ENTRIES + UTANG/PIUTANG/REIMBURSEMENT
ALTER TABLE public.transactions DISABLE TRIGGER USER;
ALTER TABLE public.debts_receivables DISABLE TRIGGER USER;

DO $seed_ops$
DECLARE
  v_staf_id uuid;
  v_finance_id uuid;
  v_manager_id uuid;
  v_any_user uuid;
  v_staf_name text;

  v_acc_bank uuid;
  v_acc_petty uuid;
  v_acc_ewallet uuid;
  v_acc_bank_bal numeric;
  v_acc_petty_bal numeric;

  v_cat_inc_ppn uuid;
  v_cat_inc_jasa uuid;
  v_cat_exp_bbm uuid;
  v_cat_exp_atk uuid;
  v_cat_exp_vendor uuid;
  v_cat_exp_dinas uuid;

  v_cc_ops uuid;
  v_cc_prj uuid;
  v_cc_umm uuid;

  v_trx_id uuid;
BEGIN
  -- Ambil profil user yang tersedia di database Anda
  SELECT id INTO v_staf_id FROM public.profiles WHERE role = 'staf' LIMIT 1;
  SELECT id INTO v_finance_id FROM public.profiles WHERE role = 'finance' LIMIT 1;
  SELECT id INTO v_manager_id FROM public.profiles WHERE role = 'manager' LIMIT 1;
  SELECT id INTO v_any_user FROM public.profiles LIMIT 1;

  IF v_any_user IS NULL THEN
    RAISE NOTICE 'Belum ada data di public.profiles. Buat minimal 1 user dulu lalu jalankan ulang seed ini.';
    RETURN;
  END IF;

  v_staf_id := COALESCE(v_staf_id, v_any_user);
  v_finance_id := COALESCE(v_finance_id, v_any_user);
  v_manager_id := COALESCE(v_manager_id, v_any_user);

  SELECT full_name INTO v_staf_name FROM public.profiles WHERE id = v_staf_id;

  SELECT id, balance INTO v_acc_bank, v_acc_bank_bal
  FROM public.accounts WHERE type = 'bank' ORDER BY created_at ASC LIMIT 1;

  SELECT id, balance INTO v_acc_petty, v_acc_petty_bal
  FROM public.accounts WHERE is_petty_cash = true ORDER BY created_at ASC LIMIT 1;

  SELECT id INTO v_acc_ewallet
  FROM public.accounts WHERE type = 'ewallet' ORDER BY created_at ASC LIMIT 1;

  v_acc_bank := COALESCE(v_acc_bank, v_acc_petty);
  v_acc_petty := COALESCE(v_acc_petty, v_acc_bank);
  v_acc_ewallet := COALESCE(v_acc_ewallet, v_acc_bank);
  v_acc_bank_bal := COALESCE(v_acc_bank_bal, 100000000);
  v_acc_petty_bal := COALESCE(v_acc_petty_bal, 5000000);

  SELECT id INTO v_cat_inc_ppn FROM public.categories WHERE name = 'Penjualan B2B (Kena PPN)' LIMIT 1;
  SELECT id INTO v_cat_inc_jasa FROM public.categories WHERE name = 'Pendapatan Jasa Implementasi' LIMIT 1;
  SELECT id INTO v_cat_exp_bbm FROM public.categories WHERE name = 'BBM & Transportasi Lapangan' LIMIT 1;
  SELECT id INTO v_cat_exp_atk FROM public.categories WHERE name = 'ATK & Kebutuhan Kas Kecil' LIMIT 1;
  SELECT id INTO v_cat_exp_vendor FROM public.categories WHERE name = 'Jasa Vendor & Konsultan (PPh 23)' LIMIT 1;
  SELECT id INTO v_cat_exp_dinas FROM public.categories WHERE name = 'Konsumsi & Perjalanan Dinas' LIMIT 1;

  SELECT id INTO v_cc_ops FROM public.cost_centers WHERE code = 'OPS' LIMIT 1;
  SELECT id INTO v_cc_prj FROM public.cost_centers WHERE code = 'PRJ' LIMIT 1;
  SELECT id INTO v_cc_umm FROM public.cost_centers WHERE code = 'UMM' LIMIT 1;

  -- A. Pemasukan APPROVED dengan PPN 11% (untuk tes Laba Rugi, Arus Kas, & Pajak PPN Keluaran)
  IF NOT EXISTS (SELECT 1 FROM public.transactions WHERE transaction_code = 'TRX-DUMMY-001') THEN
    INSERT INTO public.transactions (
      transaction_code, user_id, account_id, category_id, cost_center_id,
      type, amount, base_amount, is_ppn, ppn_rate, ppn_amount,
      is_pph, pph_rate, pph_amount, funding_source, transaction_date,
      description, status, approved_by, approved_at, created_at
    ) VALUES (
      'TRX-DUMMY-001', v_finance_id, v_acc_bank, v_cat_inc_ppn, v_cc_prj,
      'income', 22200000, 20000000, true, 11, 2200000,
      false, 2, 0, 'company_cash', CURRENT_DATE - 5,
      'Pelunasan termin 1 implementasi sistem PT Nusantara Makmur (PPN 11%)',
      'approved', v_manager_id, now() - INTERVAL '5 days', now() - INTERVAL '5 days'
    )
    RETURNING id INTO v_trx_id;

    INSERT INTO public.ledger_entries (transaction_id, account_id, entry_type, amount, balance_after, recorded_at)
    VALUES (v_trx_id, v_acc_bank, 'credit', 22200000, v_acc_bank_bal, now() - INTERVAL '5 days')
    ON CONFLICT (transaction_id) DO NOTHING;
  END IF;

  -- B. Pengeluaran APPROVED dengan PPN 11% + PPh 23 (2%) (untuk tes Pajak PPN Masukan & PPh)
  IF NOT EXISTS (SELECT 1 FROM public.transactions WHERE transaction_code = 'TRX-DUMMY-002') THEN
    INSERT INTO public.transactions (
      transaction_code, user_id, account_id, category_id, cost_center_id,
      type, amount, base_amount, is_ppn, ppn_rate, ppn_amount,
      is_pph, pph_rate, pph_amount, funding_source, transaction_date,
      description, status, approved_by, approved_at, created_at
    ) VALUES (
      'TRX-DUMMY-002', v_finance_id, v_acc_bank, v_cat_exp_vendor, v_cc_prj,
      'expense', 10900000, 10000000, true, 11, 1100000,
      true, 2, 200000, 'company_cash', CURRENT_DATE - 3,
      'Jasa audit server & jaringan CV Mitra Teknologi (PPN 11% & PPh 23 2%)',
      'approved', v_manager_id, now() - INTERVAL '3 days', now() - INTERVAL '3 days'
    )
    RETURNING id INTO v_trx_id;

    INSERT INTO public.ledger_entries (transaction_id, account_id, entry_type, amount, balance_after, recorded_at)
    VALUES (v_trx_id, v_acc_bank, 'debit', 10900000, v_acc_bank_bal - 10900000, now() - INTERVAL '3 days')
    ON CONFLICT (transaction_id) DO NOTHING;
  END IF;

  -- C. Pengeluaran Kas Kecil (Petty Cash) APPROVED
  IF NOT EXISTS (SELECT 1 FROM public.transactions WHERE transaction_code = 'TRX-DUMMY-003') THEN
    INSERT INTO public.transactions (
      transaction_code, user_id, account_id, category_id, cost_center_id,
      type, amount, base_amount, is_ppn, ppn_rate, ppn_amount,
      is_pph, pph_rate, pph_amount, funding_source, transaction_date,
      description, status, approved_by, approved_at, created_at
    ) VALUES (
      'TRX-DUMMY-003', v_staf_id, v_acc_petty, v_cat_exp_atk, v_cc_umm,
      'expense', 425000, 425000, false, 11, 0,
      false, 2, 0, 'petty_cash', CURRENT_DATE - 2,
      'Pembelian kertas A4, tinta printer, dan map arsip kantor (Kas Kecil)',
      'approved', v_finance_id, now() - INTERVAL '2 days', now() - INTERVAL '2 days'
    )
    RETURNING id INTO v_trx_id;

    INSERT INTO public.ledger_entries (transaction_id, account_id, entry_type, amount, balance_after, recorded_at)
    VALUES (v_trx_id, v_acc_petty, 'debit', 425000, v_acc_petty_bal - 425000, now() - INTERVAL '2 days')
    ON CONFLICT (transaction_id) DO NOTHING;
  END IF;

  -- D. Pengeluaran REIMBURSEMENT APPROVED + otomatis tercatat di Utang Reimbursement
  IF NOT EXISTS (SELECT 1 FROM public.transactions WHERE transaction_code = 'TRX-DUMMY-004') THEN
    INSERT INTO public.transactions (
      transaction_code, user_id, account_id, category_id, cost_center_id,
      type, amount, base_amount, funding_source, reimbursement_status,
      transaction_date, description, status, approved_by, approved_at, created_at
    ) VALUES (
      'TRX-DUMMY-004', v_staf_id, v_acc_petty, v_cat_exp_dinas, v_cc_ops,
      'expense', 680000, 680000, 'reimbursement', 'unpaid',
      CURRENT_DATE - 1, 'Biaya tol, parkir, dan konsumsi kunjungan klien Bekasi (Uang Pribadi)',
      'approved', v_manager_id, now() - INTERVAL '1 day', now() - INTERVAL '1 day'
    )
    RETURNING id INTO v_trx_id;

    INSERT INTO public.debts_receivables (
      type, party_name, invoice_number, amount, paid_amount, due_date,
      status, notes, linked_transaction_id, created_by, is_reimbursement, employee_id
    ) VALUES (
      'utang',
      'Reimbursement - ' || COALESCE(v_staf_name, 'Staf Operasional'),
      'TRX-DUMMY-004',
      680000,
      0,
      CURRENT_DATE + 5,
      'unpaid',
      'Reimbursement kunjungan klien Bekasi (belum diganti)',
      v_trx_id,
      v_manager_id,
      true,
      v_staf_id
    );
  END IF;

  -- E. Transaksi REJECTED (agar Staf bisa langsung tes fitur RESUBMIT / Ajukan Ulang)
  IF NOT EXISTS (SELECT 1 FROM public.transactions WHERE transaction_code = 'TRX-DUMMY-005') THEN
    INSERT INTO public.transactions (
      transaction_code, user_id, account_id, category_id, cost_center_id,
      type, amount, base_amount, funding_source, transaction_date,
      description, status, rejection_note, approved_by, approved_at, created_at
    ) VALUES (
      'TRX-DUMMY-005', v_staf_id, v_acc_petty, v_cat_exp_bbm, v_cc_ops,
      'expense', 350000, 350000, 'petty_cash', CURRENT_DATE - 1,
      'Isi BBM operasional armada pengiriman area Selatan',
      'rejected',
      'Foto struk SPBU kurang jelas dan nominal di nota tertulis Rp 320.000. Mohon perbaiki lalu ajukan ulang.',
      v_manager_id, now() - INTERVAL '12 hours', now() - INTERVAL '1 day'
    );
  END IF;

  -- F. Transaksi PENDING rutin <= Rp 5 jt (bisa di-approve Finance atau Manager)
  IF NOT EXISTS (SELECT 1 FROM public.transactions WHERE transaction_code = 'TRX-DUMMY-006') THEN
    INSERT INTO public.transactions (
      transaction_code, user_id, account_id, category_id, cost_center_id,
      type, amount, base_amount, is_ppn, ppn_rate, ppn_amount,
      funding_source, transaction_date, description, status, created_at
    ) VALUES (
      'TRX-DUMMY-006', v_staf_id, v_acc_ewallet, v_cat_exp_bbm, v_cc_ops,
      'expense', 888000, 800000, true, 11, 88000,
      'company_cash', CURRENT_DATE,
      'Pengiriman paket logistik ekspres ke cabang Bandung (PPN 11%)',
      'pending', now() - INTERVAL '3 hours'
    );
  END IF;

  -- G. Transaksi PENDING besar > Rp 5 jt (wajib Approval Manager)
  IF NOT EXISTS (SELECT 1 FROM public.transactions WHERE transaction_code = 'TRX-DUMMY-007') THEN
    INSERT INTO public.transactions (
      transaction_code, user_id, account_id, category_id, cost_center_id,
      type, amount, base_amount, is_ppn, ppn_rate, ppn_amount,
      funding_source, transaction_date, description, status, created_at
    ) VALUES (
      'TRX-DUMMY-007', v_finance_id, v_acc_bank, v_cat_exp_vendor, v_cc_prj,
      'expense', 13320000, 12000000, true, 11, 1320000,
      'company_cash', CURRENT_DATE,
      'Pembelian lisensi cloud server tahunan proyek klien (PPN 11%)',
      'pending', now() - INTERVAL '1 hour'
    );
  END IF;

  -- 5. UTANG & PIUTANG DUMMY (Parsial, Segera Jatuh Tempo, Overdue, & Pending Approval Bayar Utang)
  IF NOT EXISTS (SELECT 1 FROM public.debts_receivables WHERE invoice_number = 'INV-AR-2026-01') THEN
    INSERT INTO public.debts_receivables (
      type, party_name, invoice_number, amount, paid_amount, due_date,
      status, notes, created_by, is_reimbursement
    ) VALUES (
      'piutang', 'PT Global Retail Sejahtera', 'INV-AR-2026-01',
      15000000, 6000000, CURRENT_DATE + 2,
      'partial', 'DP 40% sudah diterima, sisa termin pelunasan H-2 jatuh tempo',
      v_finance_id, false
    );
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.debts_receivables WHERE invoice_number = 'INV-AR-2026-02') THEN
    INSERT INTO public.debts_receivables (
      type, party_name, invoice_number, amount, paid_amount, due_date,
      status, notes, created_by, is_reimbursement
    ) VALUES (
      'piutang', 'CV Maju Bersama Logistik', 'INV-AR-2026-02',
      8500000, 0, CURRENT_DATE - 3,
      'unpaid', 'Tagihan maintenance bulanan (terlambat 3 hari)',
      v_finance_id, false
    );
  END IF;

  -- Utang Supplier yang sedang diajukan Finance untuk Approval Manager (tampil di tab Utang pada Approval Manager)
  IF NOT EXISTS (SELECT 1 FROM public.debts_receivables WHERE invoice_number = 'INV-AP-2026-01') THEN
    INSERT INTO public.debts_receivables (
      type, party_name, invoice_number, amount, paid_amount, due_date,
      status, notes, created_by, is_reimbursement,
      approval_status, requested_account_id, requested_payment_amount
    ) VALUES (
      'utang', 'CV Sumber Packaging Jaya', 'INV-AP-2026-01',
      7200000, 0, CURRENT_DATE + 1,
      'unpaid', 'Pembelian dus kemasan & bahan baku batch Desember',
      v_finance_id, false,
      'pending', v_acc_bank, 7200000
    );
  END IF;

  -- Reimbursement tambahan yang masih menunggu penggantian
  IF NOT EXISTS (SELECT 1 FROM public.debts_receivables WHERE invoice_number = 'RMB-2026-002') THEN
    INSERT INTO public.debts_receivables (
      type, party_name, invoice_number, amount, paid_amount, due_date,
      status, notes, created_by, is_reimbursement, employee_id
    ) VALUES (
      'utang',
      'Reimbursement - ' || COALESCE(v_staf_name, 'Staf Operasional'),
      'RMB-2026-002',
      275000, 0, CURRENT_DATE + 3,
      'unpaid', 'Pembelian kabel HDMI & adaptor presentasi klien',
      v_staf_id, true, v_staf_id
    );
  END IF;
END;
$seed_ops$;

ALTER TABLE public.transactions ENABLE TRIGGER USER;
ALTER TABLE public.debts_receivables ENABLE TRIGGER USER;
