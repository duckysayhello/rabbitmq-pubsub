"""Thời khóa biểu (subscriber): thêm môn, in danh sách môn của sinh viên."""
import os

from common import base_parser, load_state, run_subscriber, save_state

STATE_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "tkb_state.json")


def main():
    args = base_parser("Subscriber Thời khóa biểu", "q.tkb").parse_args()
    if args.reset and os.path.exists(STATE_FILE):
        os.remove(STATE_FILE)
    state = load_state(STATE_FILE, {"processed": [], "tkb": {}})
    processed = set(state["processed"])

    def handle(ev):
        sv, eid = ev["student_id"], ev["event_id"]
        if eid in processed:
            print(f"[TKB] Bỏ qua thông báo trùng {eid}")
            return
        mon = state["tkb"].setdefault(sv, [])
        if ev["course_id"] not in mon:  # thêm môn đã có thì không đổi gì
            mon.append(ev["course_id"])
        processed.add(eid)
        state["processed"] = sorted(processed)
        save_state(STATE_FILE, state)
        print(f"[TKB] Thêm {ev['course_id']} cho {sv}. Danh sách môn: {', '.join(mon)}")

    run_subscriber("TKB", args, handle)


if __name__ == "__main__":
    main()
