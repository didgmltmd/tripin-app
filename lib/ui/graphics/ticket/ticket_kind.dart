// 보딩 티켓 변형과 높이(명세 §3.4 티켓·§6.2-6). 스켈레톤·티켓이 함께 쓴다.
enum TicketVariant { list, header, invite, preview }

/// 변형 높이(테두리 포함, 웹 ticket.tsx)
double ticketHeight(TicketVariant v) => switch (v) {
      TicketVariant.list => 222,
      TicketVariant.header => 110,
      TicketVariant.invite => 274,
      TicketVariant.preview => 222,
    };

/// 그루터기 폭
double ticketStubWidth(TicketVariant v) => switch (v) {
      TicketVariant.header => 88,
      _ => 96,
    };
