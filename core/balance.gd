# 調整値。数値はここだけに置く(INV-7)。§9.9 の調整値は Phase 1 で足し、調整画面で決めて §8.2 に書く。
# Phase 0 では刻みと 1 フレームの上限、--smoke の長さだけを使う。
# 写し元: knock-chain の core/balance.gd(コミット 242bcba)。
extends RefCounted

const TICK_HZ := 120
const MAX_STEPS_PER_FRAME := 8
const SMOKE_SECONDS := 1.0  # --smoke でタイトルを出してから終わるまで(§9.10・AC-3)
