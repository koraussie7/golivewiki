-- =============================================================================
-- banchan-ops-checks.sql — §7 운영 지표 검증 (0007)
--
-- 사용법
--   psql -v ON_ERROR_STOP=1 -f tests/banchan-ops-checks.sql
--   기대: 마지막에 "OK n checks" 출력, 실패 시 예외로 중단.
--
-- 이 파일은 "값이 정확한가"를 검사한다. RPC 가 도는지만 보는 게 아니다.
--   fixtures 는 tests/banchan-ops-seed.sql 이 넣는다:
--     서울치킨(오늘-2): 예약 3 (수령2[paid,unpaid] + 노쇼1) · 단가 15000
--     부산반찬(오늘-1): 예약 2 (수령1[paid] + 취소1) · 단가 6000
--   기대 합계: 예약 5 · 수령 3 · 취소 1 · 노쇼 1 · 현장결제 1
-- =============================================================================
\set ON_ERROR_STOP on

do $$
declare
  r record;
  s record;
  n int := 0;
begin
  -- 관리자 컨텍스트 (fixtures 에서 만든 관리자)
  perform set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);

  select * into s from public.banchan_ops_summary(current_date - 7, current_date);

  assert s.reservations = 5,
    format('reservations: expected 5, got %s', s.reservations);
  n := n + 1;

  assert s.collected = 3,
    format('collected: expected 3, got %s', s.collected);
  n := n + 1;

  assert s.cancelled = 1,
    format('cancelled: expected 1, got %s', s.cancelled);
  n := n + 1;

  assert s.no_show = 1,
    format('no_show: expected 1, got %s', s.no_show);
  n := n + 1;

  assert s.paid_at_store = 1,
    format('paid_at_store: expected 1, got %s', s.paid_at_store);
  n := n + 1;

  -- 활성 가게 = 기간 내 예약이 발생한 판매자 수 (누적, 참고용)
  --   대구분식은 예약이 0건이라 여기에 포함되면 안 된다.
  assert s.active_sellers = 2,
    format('active_sellers: expected 2 (예약 있는 가게만), got %s', s.active_sellers);
  n := n + 1;

  -- §7 의 "일일 활성 가게 수" = 날짜별 활성 가게의 평균
  --   2일 전: 서울치킨 1곳 · 1일 전: 부산반찬 1곳 · 3일 전: 0곳(예약 없음)
  --   avg(1, 1) = 1  (예약이 있는 날만 계산되므로 0인 날은 빠진다)
  assert s.active_sellers_per_day = 1,
    format('active_sellers_per_day: expected 1, got %s', s.active_sellers_per_day);
  n := n + 1;

  -- 평균 단가 (15000*3 + 6000*2) / 5 = 11400
  assert s.avg_reservation_minor = 11400,
    format('avg_reservation_minor: expected 11400, got %s', s.avg_reservation_minor);
  n := n + 1;

  -- 변환율 3/5 = 60.00
  assert s.reservation_to_sale_pct = 60.00,
    format('reservation_to_sale_pct: expected 60.00, got %s', s.reservation_to_sale_pct);
  n := n + 1;

  -- 노쇼율 1/5 = 20.00
  assert s.no_show_rate_pct = 20.00,
    format('no_show_rate_pct: expected 20.00, got %s', s.no_show_rate_pct);
  n := n + 1;

  -- 현장결제 비율: 수령 3건 중 미결제 1건 = 33.33
  assert s.paid_at_store_pct = 33.33,
    format('paid_at_store_pct: expected 33.33, got %s', s.paid_at_store_pct);
  n := n + 1;

  assert s.currency = 'KRW',
    format('currency: expected KRW, got %s', s.currency);
  n := n + 1;

  -- --- 일별 시계열: 3일치 ---
  --   current_date-3 대구분식 공고(예약 0) · current_date-2 서울치킨 · current_date-1 부산반찬
  --   공고만 있고 예약이 없어도 그 날짜 행은 0 값으로 나온다(운영자가 "그날 아무 일도
  --   없었다" 를 볼 수 있어야 하므로 의도된 동작).
  select count(*) into r from public.banchan_ops_daily_series(current_date - 7, current_date);
  assert r.count = 3,
    format('daily_series rows: expected 3, got %s', r.count);
  n := n + 1;

  -- 예약 0건인 날짜는 reservations=0 이어야 한다
  select * into r from public.banchan_ops_daily_series(current_date - 7, current_date)
   where service_date = current_date - 3;
  assert r.reservations = 0,
    format('daily_series[current_date-3].reservations: expected 0, got %s', r.reservations);
  n := n + 1;

  -- --- 메뉴 순위: 1위는 예약 3건 메뉴 ---
  select * into r from public.banchan_ops_dish_ranking(current_date - 7, current_date, null, 1);
  assert r.reservations = 3,
    format('dish_ranking[0].reservations: expected 3, got %s', r.reservations);
  n := n + 1;

  -- --- 도시별: 3개 도시 (서울·부산·대구, 대구는 예약 0건) ---
  select count(*) into r from public.banchan_ops_city;
  assert r.count = 3,
    format('ops_city rows: expected 3, got %s', r.count);
  n := n + 1;

  -- 예약이 없는 도시도 판매자 집계에는 나타나야 한다
  select * into r from public.banchan_ops_city where city_name = '대구';
  assert r.sellers_total = 1 and r.sellers_approved = 1,
    format('대구분식 city row: expected 1 seller approved, got %s/%s',
           r.sellers_total, r.sellers_approved);
  n := n + 1;

  raise notice 'OK % checks', n;
end $$;
