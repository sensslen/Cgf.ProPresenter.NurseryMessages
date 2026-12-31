import { messageUpdateSchema } from '../types/proPresenter'
import type {
  Message,
  MessageUpdate,
  TriggerPayload,
} from '../types/proPresenter'
import { normalizeConnectionUrl } from '../utils/urlEncoding'

export class StreamError extends Error {
  constructor(
    message: string,
    readonly statusCode: number,
  ) {
    super(message)
    this.name = 'StreamError'
  }
}

export class StreamProtocolError extends Error {}

const MAX_MESSAGE_LENGTH = 1_048_576
const REQUEST_TIMEOUT_MS = 15_000

/** Follows `signal` and also aborts when the timeout passes before it is cleared. */
function abortAfterTimeout(signal: AbortSignal) {
  signal.throwIfAborted()
  const controller = new AbortController()
  const abort = () => controller.abort(signal.reason)
  signal.addEventListener('abort', abort, { once: true })
  const timeout = setTimeout(
    () =>
      controller.abort(new DOMException('Request timed out', 'TimeoutError')),
    REQUEST_TIMEOUT_MS,
  )
  return {
    signal: controller.signal,
    clearTimeout: () => clearTimeout(timeout),
    dispose: () => {
      clearTimeout(timeout)
      signal.removeEventListener('abort', abort)
    },
  }
}

export async function* streamMessages(
  url: string,
  signal: AbortSignal,
): AsyncGenerator<MessageUpdate> {
  const resource = `${normalizeConnectionUrl(url)}/v1/messages?chunked=true`
  const request = abortAfterTimeout(signal)
  try {
    const response = await fetch(resource, { signal: request.signal })
    // Only connecting is limited. An open stream may stay silent indefinitely.
    request.clearTimeout()
    yield* readMessages(response, signal)
  } finally {
    request.dispose()
  }
}

async function* readMessages(
  response: Response,
  signal: AbortSignal,
): AsyncGenerator<MessageUpdate> {
  if (!response.ok) {
    await response.body?.cancel()
    throw new StreamError(
      `Failed to stream messages: ${response.status}`,
      response.status,
    )
  }
  if (!response.body) {
    throw new StreamProtocolError('Message stream has no body')
  }

  const reader = response.body.getReader()
  const decoder = new TextDecoder('utf-8', { fatal: true })
  let buffer = ''
  let offset = 0
  let depth = 0
  let inString = false
  let escaped = false

  try {
    while (true) {
      const { value, done } = await reader.read()
      signal.throwIfAborted()
      try {
        buffer += decoder.decode(value, { stream: !done })
      } catch {
        throw new StreamProtocolError('Message stream contains invalid UTF-8')
      }

      let start = 0
      while (offset < buffer.length) {
        const ch = buffer[offset]
        if (offset - start >= MAX_MESSAGE_LENGTH) {
          throw new StreamProtocolError('Message exceeds 1,048,576 characters')
        }
        if (depth === 0) {
          if (/\s/.test(ch)) {
            start = ++offset
            continue
          }
          if (ch !== '{' && ch !== '[') {
            throw new StreamProtocolError(
              'Expected a JSON message or message list',
            )
          }
        }

        if (inString) {
          if (escaped) escaped = false
          else if (ch === '\\') escaped = true
          else if (ch === '"') inString = false
        } else if (ch === '"') {
          inString = true
        } else if (ch === '{' || ch === '[') {
          depth++
        } else if (ch === '}' || ch === ']') {
          depth--
        }
        offset++

        if (depth === 0) {
          let parsed: unknown
          try {
            parsed = JSON.parse(buffer.slice(start, offset))
          } catch {
            throw new StreamProtocolError(
              'Message stream contains invalid JSON',
            )
          }
          const result = messageUpdateSchema.safeParse(parsed)
          if (!result.success) {
            throw new StreamProtocolError(
              `Invalid message payload: ${result.error.message}`,
            )
          }
          yield result.data
          signal.throwIfAborted()
          start = offset
        }
      }
      buffer = buffer.slice(start)
      offset -= start
      if (done) {
        if (buffer.trim()) {
          throw new StreamProtocolError(
            'Message stream ended with incomplete JSON',
          )
        }
        return
      }
    }
  } finally {
    try {
      await reader.cancel()
    } finally {
      reader.releaseLock()
    }
  }
}

export function createTriggerPayload(
  message: Message,
  values: Record<string, string>,
): TriggerPayload {
  return message.tokens.map((token) => ({
    ...token,
    ...(token.text
      ? {
          text: {
            ...token.text,
            text: Object.prototype.hasOwnProperty.call(values, token.name)
              ? values[token.name]
              : '',
          },
        }
      : {}),
  }))
}

async function requestMessage(
  resource: string,
  init: RequestInit,
  signal: AbortSignal,
): Promise<void> {
  const request = abortAfterTimeout(signal)
  try {
    const response = await fetch(resource, {
      ...init,
      signal: request.signal,
    })
    request.signal.throwIfAborted()
    await response.body?.cancel()
    request.signal.throwIfAborted()
    if (!response.ok) {
      throw new StreamError(
        `Message request failed: ${response.status}`,
        response.status,
      )
    }
  } catch (error) {
    request.signal.throwIfAborted()
    throw error
  } finally {
    request.dispose()
  }
}

export function triggerMessage(
  url: string,
  id: string,
  payload: TriggerPayload,
  signal: AbortSignal,
): Promise<void> {
  return requestMessage(
    `${normalizeConnectionUrl(url)}/v1/message/${encodeURIComponent(id)}/trigger`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
    },
    signal,
  )
}

export function clearMessage(
  url: string,
  id: string,
  signal: AbortSignal,
): Promise<void> {
  return requestMessage(
    `${normalizeConnectionUrl(url)}/v1/message/${encodeURIComponent(id)}/clear`,
    {},
    signal,
  )
}
