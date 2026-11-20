-- =============================================================================
-- banchan_demo_seed.sql — production 데모용 테스트 데이터
--
-- 목적
--   §7 운영 지표 화면이 실제로 계산되는 모습을 확인하기 위한 데이터.
--   모든 행은 [TEST] / TEST- 표식으로 구분되며 banchan_demo_delete.sql 로
--   깨끗하게 지울 수 있다.
--
-- 지우는 순서(자식 → 부모): preorders → offers → dishes → sellers → cities
-- =============================================================================
begin;

-- --- 1. 도시 (대구는 예약 0건 대조군) ---------------------------------------
insert into public.cities (id, country_code, name, timezone, latitude, longitude) values
  ('c1111111-0000-4000-8000-000000000001', 'KR', '[TEST] 서울', 'Asia/Seoul', 37.5665, 126.9780),
  ('c1111111-0000-4000-8000-000000000002', 'KR', '[TEST] 부산', 'Asia/Seoul', 35.1796, 129.0756),
  ('c1111111-0000-4000-8000-000000000003', 'KR', '[TEST] 대구', 'Asia/Seoul', 35.8714, 128.6014)
on conflict (id) do nothing;

-- --- 2. 판매자 --------------------------------------------------------------
insert into public.sellers (
  id, owner_user_id, city_id, name, public_address,
  latitude, longitude, approval_status, approved_at, created_at
) values
  ('51111111-0000-4000-8000-000000000001', '66f34b07-676a-4fca-b24f-19c19254263b',
   'c1111111-0000-4000-8000-000000000001', '[TEST] 서울치킨', '서울시 강남구 테스트로 1',
   37.4979, 127.0276, 'approved', now() - interval '20 days', now() - interval '20 days'),
  ('51111111-0000-4000-8000-000000000002', '66f34b07-676a-4fca-b24f-19c19254263b',
   'c1111111-0000-4000-8000-000000000002', '[TEST] 부산반찬', '부산시 해운대구 테스트로 2',
   35.1631, 129.1635, 'approved', now() - interval '5 days',  now() - interval '5 days'),
  ('51111111-0000-4000-8000-000000000003', '66f34b07-676a-4fca-b24f-19c19254263b',
   'c1111111-0000-4000-8000-000000000003', '[TEST] 대구분식', '대구시 중구 테스트로 3',
   35.8693, 128.6060, 'approved', now() - interval '3 days',  now() - interval '3 days')
on conflict (id) do nothing;

-- --- 3. 메뉴 ----------------------------------------------------------------
insert into public.dishes (id, seller_id, name, category, allergens, status) values
  ('d1111111-0000-4000-8000-000000000001', '51111111-0000-4000-8000-000000000001',
   '[TEST] 오늘의 치킨', 'chicken', '{}', 'active'),
  ('d1111111-0000-4000-8000-000000000002', '51111111-0000-4000-8000-000000000002',
   '[TEST] 멸치볶음', 'banchan', '{"fish"}', 'active'),
  ('d1111111-0000-4000-8000-000000000003', '51111111-0000-4000-8000-000000000003',
   '[TEST] 어묵볶음', 'banchan', '{"fish"}', 'active')
on conflict (id) do nothing;

-- --- 4. 공고 ----------------------------------------------------------------
insert into public.dish_offers (
  id, dish_id, service_date, currency, unit_price_minor, currency_exponent,
  order_deadline, pickup_start, pickup_end, pickup_place,
  min_qty, max_qty, cancel_notice_hours, status
) values
  ('f1111111-0000-4000-8000-000000000001', 'd1111111-0000-4000-8000-000000000001',
   current_date - 2, 'KRW', 15000, 0,
   now() - interval '3 days', now() - interval '2 days', now() - interval '2 days' + interval '4 hours',
   '서울시 강남구 테스트로 1, 1층', 1, 20, 2, 'closed'),
  ('f1111111-0000-4000-8000-000000000002', 'd1111111-0000-4000-8000-000000000002',
   current_date - 1, 'KRW', 6000, 0,
   now() - interval '2 days', now() - interval '1 days', now() - interval '1 days' + interval '4 hours',
   '부산시 해운대구 테스트로 2, 1층', 1, 20, 2, 'closed'),
  ('f1111111-0000-4000-8000-000000000003', 'd1111111-0000-4000-8000-000000000003',
   current_date - 3, 'KRW', 5000, 0,
   now() - interval '4 days', now() - interval '3 days', now() - interval '3 days' + interval '4 hours',
   '대구시 중구 테스트로 3, 1층', 1, 20, 2, 'closed')
on conflict (id) do nothing;

-- --- 5. 예약 ----------------------------------------------------------------
insert into public.banchan_preorders (
  offer_id, user_id, qty, reservation_code, order_status, payment_status,
  unit_price_minor_snapshot, currency_snapshot, currency_exponent_snapshot,
  contact_method, contact_value, created_at, collected_at, cancelled_at
) values
  ('f1111111-0000-4000-8000-000000000001', '66f34b07-676a-4fca-b24f-19c19254263b', 2, 'TEST-R-001',
   'collected', 'paid',    15000, 'KRW', 0, 'phone', '010-0000-0001',
   now() - interval '2 days', now() - interval '2 days', null),
  ('f1111111-0000-4000-8000-000000000001', 'f612c723-3482-4147-9d25-65e2310185c6', 1, 'TEST-R-002',
   'collected', 'unpaid',  15000, 'KRW', 0, 'phone', '010-0000-0002',
   now() - interval '2 days', now() - interval '2 days', null),
  ('f1111111-0000-4000-8000-000000000001', '9307eb0e-6299-4843-b38b-e3203a20acf8', 1, 'TEST-R-003',
   'no_show',  'unpaid',   15000, 'KRW', 0, 'phone', '010-0000-0003',
   now() - interval '2 days', null, null),
  ('f1111111-0000-4000-8000-000000000002', 'fcca1273-dd4c-44ff-a340-c427ea7a75d9', 3, 'TEST-R-004',
   'collected', 'paid',     6000, 'KRW', 0, 'phone', '010-0000-0004',
   now() - interval '1 days', now() - interval '1 days', null),
  ('f1111111-0000-4000-8000-000000000002', '8583fc9f-c801-4ba8-908f-ca6e84335232', 1, 'TEST-R-005',
   'cancelled', 'unpaid',   6000, 'KRW', 0, 'phone', '010-0000-0005',
   now() - interval '1 days', null, now() - interval '1 days')
on conflict do nothing;

commit;
