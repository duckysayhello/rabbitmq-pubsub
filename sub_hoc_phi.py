"""Học phí (subscriber): cộng số tín chỉ × đơn giá, in tổng tiền.

Idempotent: lưu mã các thông báo đã xử lý vào file, gặp lại thì bỏ qua.
Chạy với --no-idempotent để thấy lỗi cộng 2 lần (câu hỏi 5).
"""
import os

from common import base_parser, load_state, run_subscriber, save_state

DON_GIA = 500_000  # đồng / tín chỉ (tự chọn)
STATE_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "hoc_phi_state.json")


def main():
    p = base_parser("Subscriber Học phí", "q.hoc-phi")
    p.add_argument("--no-idempotent", action="store_true",
                   help="tắt kiểm tra trùng (minh họa bị cộng 2 lần)")
    args = p.parse_args()

    if args.reset and os.path.exists(STATE_FILE):
        os.remove(STATE_FILE)
    state = load_state(STATE_FILE, {"processed": [], "total": {}})
    processed = set(state["processed"])

    def handle(ev):
        sv, eid = ev["student_id"], ev["event_id"]
        if not args.no_idempotent and eid in processed:
            print(f"[Học phí] Bỏ qua thông báo trùng {eid} – tổng của {sv} "
                  f"vẫn là {state['total'].get(sv, 0):,} đ")
            return
        tien = ev["credits"] * DON_GIA
        state["total"][sv] = state["total"].get(sv, 0) + tien
        processed.add(eid)
        state["processed"] = sorted(processed)
        save_state(STATE_FILE, state)  # lưu xong mới ack (trong run_subscriber)
        print(f"[Học phí] {sv} + {ev['course_id']}: {ev['credits']} TC × {DON_GIA:,} = {tien:,} đ"
              f" -> TỔNG {state['total'][sv]:,} đ")

    run_subscriber("Học phí", args, handle)


if __name__ == "__main__":
    main()
