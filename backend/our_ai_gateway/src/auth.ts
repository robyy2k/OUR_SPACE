import { createRemoteJWKSet, jwtVerify } from 'jose';
import type { JWTVerifyGetKey } from 'jose';
import {
  GatewayHttpError,
  type GatewayEnv,
  type VerifiedAppCheck,
  type VerifiedIdentity,
} from './types.ts';

const FIREBASE_AUTH_JWKS_URL = new URL(
  'https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com',
);
const FIREBASE_APP_CHECK_JWKS_URL = new URL(
  'https://firebaseappcheck.googleapis.com/v1beta/jwks',
);

const defaultAuthJwks = createRemoteJWKSet(FIREBASE_AUTH_JWKS_URL);
const defaultAppCheckJwks = createRemoteJWKSet(FIREBASE_APP_CHECK_JWKS_URL);

export interface AuthVerifiers {
  authKeyResolver?: JWTVerifyGetKey;
  appCheckKeyResolver?: JWTVerifyGetKey;
}

export async function verifyFirebaseIdToken(
  authorizationHeader: string | null,
  env: GatewayEnv,
  verifiers?: AuthVerifiers,
): Promise<VerifiedIdentity> {
  if (!authorizationHeader || !authorizationHeader.startsWith('Bearer ')) {
    throw new GatewayHttpError(
      401,
      'MISSING_AUTH_TOKEN',
      'Cabeçalho Authorization: Bearer <Firebase ID Token> obrigatório.',
    );
  }

  const rawToken = authorizationHeader.slice('Bearer '.length).trim();
  if (rawToken.length < 20) {
    throw new GatewayHttpError(
      401,
      'INVALID_AUTH_TOKEN',
      'Firebase ID Token ausente ou malformado.',
    );
  }

  const projectId = (env.FIREBASE_PROJECT_ID || 'our-space-20d65').trim();
  const keyResolver = verifiers?.authKeyResolver ?? defaultAuthJwks;

  try {
    const { payload } = await jwtVerify(rawToken, keyResolver, {
      algorithms: ['RS256'],
      issuer: `https://securetoken.google.com/${projectId}`,
      audience: projectId,
    });

    const uid = typeof payload.sub === 'string' ? payload.sub.trim() : '';
    if (!uid || uid.length > 128) {
      throw new GatewayHttpError(
        401,
        'INVALID_UID_CLAIM',
        'Token Firebase Auth sem identificador `sub` válido.',
      );
    }

    const authTime =
      typeof payload.auth_time === 'number' ? payload.auth_time : undefined;
    const email = typeof payload.email === 'string' ? payload.email : undefined;

    return {
      uid,
      email,
      authTime,
      rawToken,
    };
  } catch (err) {
    if (err instanceof GatewayHttpError) throw err;
    throw new GatewayHttpError(
      401,
      'AUTH_TOKEN_REJECTED',
      'Firebase ID Token inválido ou expirado.',
    );
  }
}

export async function verifyFirebaseAppCheckToken(
  appCheckHeader: string | null,
  env: GatewayEnv,
  verifiers?: AuthVerifiers,
): Promise<VerifiedAppCheck> {
  const token = (appCheckHeader || '').trim();
  const bypassWhenMissing =
    env.ALLOW_DEV_APP_CHECK_BYPASS === 'true' ||
    env.APP_CHECK_ENFORCEMENT_MODE === 'monitor';

  if (!token) {
    if (bypassWhenMissing) {
      return { appId: 'monitor_unprovisioned_client', bypassed: true };
    }
    throw new GatewayHttpError(
      401,
      'MISSING_APP_CHECK_TOKEN',
      'Token Firebase App Check (X-Firebase-AppCheck) obrigatório.',
    );
  }

  const projectNumber = (env.FIREBASE_PROJECT_NUMBER || '1073744183431').trim();
  const keyResolver = verifiers?.appCheckKeyResolver ?? defaultAppCheckJwks;

  try {
    const { payload } = await jwtVerify(token, keyResolver, {
      algorithms: ['RS256'],
      issuer: `https://firebaseappcheck.googleapis.com/${projectNumber}`,
      audience: `projects/${projectNumber}`,
    });

    const appId = typeof payload.sub === 'string' ? payload.sub.trim() : '';
    if (!appId) {
      throw new GatewayHttpError(
        401,
        'INVALID_APP_CHECK_SUB',
        'Token App Check sem App ID válido.',
      );
    }

    return {
      appId,
      bypassed: false,
    };
  } catch (err) {
    if (err instanceof GatewayHttpError) throw err;
    throw new GatewayHttpError(
      401,
      'APP_CHECK_REJECTED',
      'Token Firebase App Check inválido ou expirado.',
    );
  }
}
