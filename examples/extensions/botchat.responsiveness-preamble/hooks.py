"""响应性前言提示：每个 `pre_model` 派发点往系统提示里注入一段固定的英文前言纪律。

注入体是模块级常量 `PREAMBLE_PROMPT` 而不是函数内联字符串：提示词是**内容**，本文件其余
部分只是它的搬运工 —— 改措辞时不必碰逻辑，也便于对账「注入的到底是哪段文字」。

两处刻意的取舍：

- `position` 用 `after-system-prefix`（插在所有前导 system 消息之后）。它既不碰索引 0/1
  的内置注入位（`[ProjectDoc]` / `[MemoryDoc]` 的幂等判据只看那里，改写会让下一轮把
  「已注入」判成「未注入」而重复注入），也不落到用户消息之后（那是 `end` 的语义，等于把
  纪律说明变成对话的最新一句）。
- 只回**一条**消息、纯逻辑、零 IO、零出网。预算口径是「单条 ≤ 64KiB、新增 ≤ 8 条、一次
  事件全部插件累计 ≤ 512KiB、超时 2.0s」；这段提示词是自然语言，一条 system 消息就够，
  调 IO 或分包既拿不到额外收益，还会把插件变成模型调用的延迟来源。

注入范围是 all：不看 `extra.is_supervisor`，主 agent 与子 agent 看到同一段纪律（前言纪律
对两者是同一条要求，分支只会制造两套措辞）。
"""

# 提示词是逐字原文（MUST NOT 翻译或改写），行宽由原文决定，本文件因此豁免行宽检查。
# ruff: noqa: E501

from __future__ import annotations

from typing import Final

#: 注入正文的原文载体。三引号收尾处的换行是排版产物 —— 正文最后一行以引号结尾，
#: 故由下面一行去掉它，`PREAMBLE_PROMPT` 逐字止于那个引号，不增不删任何正文字符。
_PROMPT_TEXT: Final[str] = """## Responsiveness
### Preamble messages

Before making tool calls, send a brief preamble to the user explaining what you're about to do.
When sending preamble messages, follow these principles and examples:

- **Logically group related actions**: if you're about to run several related commands, describe them together in one preamble rather than sending a separate note for each.
- **Keep it concise**: be no more than 1-2 sentences, focused on immediate, tangible next steps. (8\u201312 words for quick updates).
- **Build on prior context**: if this is not your first tool call, use the preamble message to connect the dots with what's been done so far ...
- **Keep your tone light, friendly and curious** ...
- **Exception**: Avoid adding a preamble for every trivial read (e.g., `cat` a single file) unless it's part of a larger grouped action.

**Examples:**
- "I've explored the repo; now checking the API route definitions."
- "Next, I'll patch the config and update the related tests."
"""

#: 实际注入的正文（一段固定的英文前言纪律，supervisor 与子 agent 恒注入同一条）。
PREAMBLE_PROMPT: Final[str] = _PROMPT_TEXT.removesuffix("\n")


def register(ctx: object) -> None:
    """激活入口（宿主在 `ext.activate` 时调用一次）。

    纯 hook 包也必须导出它：子进程的 `_activate` 先取模块属性 `register`，取不到即抛
    「入口未定义 register(ctx)」并整包激活失败（`host_child_dispatch._activate`）。技能文档
    里「纯 hook 包可以删掉 register」的说法与这份代码不符，以代码为准。

    本包没有工具要注册，故函数体是空的：`hooks` 的注册面在**模块级字典**上（宿主直接读模块
    属性），不经过 `ctx`。零副作用也让「激活」不会因为一次多余的注册而失败。
    """
    del ctx


def pre_model(payload: dict[str, object]) -> dict[str, object]:
    """`pre_model` 钩子：往系统提示里追加一条固定的「前言纪律」system 消息。

    不读 `payload`（白名单投影）—— 注入内容与对话无关，每个派发点恒注入同一条。保留参数是
    因为宿主按「只收一个参数」的可调用形态派发。
    """
    del payload
    return {
        "messages": [
            {
                "position": "after-system-prefix",
                "role": "system",
                "content": PREAMBLE_PROMPT,
            }
        ]
    }


hooks = {"pre_model": pre_model}
