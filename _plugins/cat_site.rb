# frozen_string_literal: true
# 우아도서관: 도서관 종류·운영시간 × 지역 목록 페이지
require_relative 'cat_pages'

module WooaCatSite
  # 분류 => [slug, 표시명, 판별 람다]
  KINDS = {
    '작은' => ['small', '작은도서관', ->(l) { l['type'] == '작은도서관' }],
    '공공' => ['public', '공공도서관', ->(l) { l['type'] == '공공도서관' }],
    '어린이' => ['children', '어린이도서관', ->(l) { l['type'] == '어린이도서관' || l['name'].to_s.include?('어린이') }],
    '야간' => ['night', '밤까지 여는 도서관', ->(l) { WooaCatSite.close_hour(l['hours_weekday']) >= 21 }],
    '주말' => ['saturday', '토요일에 여는 도서관', ->(l) { WooaCatSite.close_hour(l['hours_saturday']) >= 12 }],
    '열람석' => ['reading-room', '열람석 50석 이상 도서관', ->(l) { l['seats'].to_i >= 50 }]
  }.freeze

  def self.close_hour(text)
    m = text.to_s.match(/(\d{1,2}):\d{2}\s*~\s*(\d{1,2}):\d{2}/)
    m && m[1] != m[2] ? m[2].to_i : 0
  end

  class Generator < Jekyll::Generator
    safe true
    priority :low

    def generate(site)
      rows = site.data['libraries'].to_a.reject { |l| l['slug'].to_s.empty? }
      return if rows.empty?

      items = rows.map do |l|
        extra = []
        extra << "평일 #{l['hours_weekday']}" unless l['hours_weekday'].to_s.empty?
        extra << "휴관 #{l['closed_days']}" unless l['closed_days'].to_s.empty?
        extra << "열람석 #{WooaHub.comma(l['seats'].to_i)}석" if l['seats'].to_i.positive?
        { name: l['name'], url: "/library/#{l['slug']}/", cats: KINDS.filter_map { |k, (_, _, test)| k if test.call(l) },
          sido: l['sido'].to_s, city: l['sigungu'].to_s, dong: WooaCat.jibun_dong(l['address']), addr: l['address'],
          phone: l['tel'].to_s, sub: l['type'].to_s, extra: extra.join(' · '), books: l['books'].to_i,
          loan: l['loan_limit'].to_i, seats: l['seats'].to_i }
      end

      builder = WooaCat::Builder.new(site, items, conf)
      n = builder.build
      site.pages.each do |page|
        next unless page.data['layout'] == 'region' && page.data['sido']

        page.data['catLinks'] = builder.links_for(page.data['sido'], page.data['sigungu'])
      end
      Jekyll.logger.info 'CatGenerator:', "도서관 종류×지역 페이지 #{n}개"
    end

    private

    def conf
      {
        slugs: KINDS.to_h { |c, v| [c, v[0]] },
        labels: KINDS.to_h { |c, v| [c, v[1]] },
        title_tail: '운영시간·휴관일',
        index_title: '종류·운영시간별 도서관 찾기',
        index_lead: '작은도서관, 어린이도서관, 밤까지 여는 도서관처럼 조건을 고르면 지역별 목록을 볼 수 있습니다.',
        source: '전국도서관표준데이터 기준입니다. 운영 시간과 휴관일은 바뀔 수 있으니 방문 전에 도서관에 확인하세요.',
        stats: method(:stats),
        faq: [
          ['회원증은 어떻게 만드나요?', '대부분 신분증을 가지고 방문하면 만들 수 있습니다. 거주지 조건과 온라인 가입 여부는 도서관마다 다릅니다.'],
          ['공휴일에도 여나요?', '도서관마다 휴관일이 다릅니다. 각 도서관의 휴관일 정보를 확인하세요.']
        ]
      }
    end

    def stats(list, _kind)
      lines = []
      big = list.max_by { |i| i[:books] }
      lines << "장서가 가장 많은 곳: #{big[:name]} (#{WooaHub.comma(big[:books])}권)" if big && big[:books].positive?
      seats = list.max_by { |i| i[:seats] }
      lines << "열람석이 가장 많은 곳: #{seats[:name]} (#{WooaHub.comma(seats[:seats])}석)" if seats && seats[:seats].positive?
      loans = list.map { |i| i[:loan] }.select(&:positive?).sort
      lines << "1인 대출 권수(중간값): #{loans[loans.size / 2]}권" if loans.size >= 3
      return '' if lines.empty?

      %(<ul class="hub-facts">#{lines.map { |l| "<li>#{WooaHub.h(l)}</li>" }.join}</ul>)
    end
  end
end
