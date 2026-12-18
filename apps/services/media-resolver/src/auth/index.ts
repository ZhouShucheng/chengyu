import 'fastify'
import type { FastifyRequest } from 'fastify'
import { config } from '../config.ts'
import { AppError } from '../errors.ts'
import { findSession, type AuthUser } from './session.ts'

declare module 'fastify' {
  interface FastifyRequest {
    user?: AuthUser
  }
}

export type { AuthUser }
export type { UserIdentity } from './session.ts'
export { createSession, deleteOtherSessions, deleteSession, findSession } from './session.ts'
export { loginUser, registerUser, updateProfile, changePassword, deleteAccount } from './users.ts'
export type { ProfileInput } from './users.ts'

export function bearerOf(header: string | undefined): string {
  if (!header?.startsWith('Bearer ')) return ''
  return header.slice(7).trim()
}

export function cookieValue(header: string | undefined, name: string): string {
  if (!header) return ''
  for (const part of header.split(';')) {
    const index = part.indexOf('=')
    if (index === -1) continue
    if (part.slice(0, index).trim() === name) {
      const raw = part.slice(index + 1).trim()
      try {
        return decodeURIComponent(raw)
      } catch {
        return raw
      }
    }
  }
  return ''
}

export function sessionCookie(token: string): string {
  const maxAge = Math.floor(config.sessionTtlMs / 1000)
  return [
    `${config.sessionCookie}=${token}`,
    'Path=/',
    'HttpOnly',
    'SameSite=Lax',
    `Max-Age=${maxAge}`,
    ...(config.cookieSecure ? ['Secure'] : [])
  ].join('; ')
}

export function clearedSessionCookie(): string {
  return [
    `${config.sessionCookie}=`,
    'Path=/',
    'HttpOnly',
    'SameSite=Lax',
    'Max-Age=0',
    ...(config.cookieSecure ? ['Secure'] : [])
  ].join('; ')
}

export async function authenticateRequest(request: FastifyRequest): Promise<AuthUser | null> {
  if (!config.authEnabled) return null
  const token =
    bearerOf(request.headers.authorization) ||
    cookieValue(request.headers.cookie, config.sessionCookie)
  if (!token) return null
  return findSession(token)
}

export function requireUser(request: FastifyRequest): AuthUser {
  if (!request.user) {
    throw new AppError('UNAUTHORIZED', '请先登录', 401)
  }
  return request.user
}
