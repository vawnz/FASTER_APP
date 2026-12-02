// Zero-dependency Vercel Serverless Function for FASTER FCM HTTP v1 Push Notifications.
// Delivers background push notifications to downloaded Android APKs and Web browsers.
//
// Required Vercel Environment Variables (Project Settings -> Environment Variables):
//   FIREBASE_SERVICE_ACCOUNT_JSON  - Full JSON contents of your Firebase Service Account key
//   SUPABASE_URL                   - https://ofdxpepncrzrfzarvjtb.supabase.co
//   SUPABASE_ANON_KEY              - Your Supabase anon/public API key (or service_role key)

const crypto = require('crypto');

function base64UrlEncode(input) {
  return Buffer.from(input)
    .toString('base64')
    .replace(/=/g, '')
    .replace(/\+/g, '-')
    .replace(/\//g, '_');
}

async function getGoogleAccessToken(serviceAccount) {
  const now = Math.floor(Date.now() / 1000);
  const header = base64UrlEncode(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claimSet = base64UrlEncode(
    JSON.stringify({
      iss: serviceAccount.client_email,
      scope: 'https://www.googleapis.com/auth/firebase.messaging',
      aud: 'https://oauth2.googleapis.com/token',
      iat: now,
      exp: now + 3600,
    })
  );

  const unsignedJwt = `${header}.${claimSet}`;
  const signer = crypto.createSign('RSA-SHA256');
  signer.update(unsignedJwt);
  const signature = signer
    .sign(serviceAccount.private_key, 'base64')
    .replace(/=/g, '')
    .replace(/\+/g, '-')
    .replace(/\//g, '_');

  const jwt = `${unsignedJwt}.${signature}`;

  const tokenRes = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: jwt,
    }),
  });

  if (!tokenRes.ok) {
    const errText = await tokenRes.text();
    throw new Error(`OAuth2 token exchange failed (${tokenRes.status}): ${errText}`);
  }
  const tokenJson = await tokenRes.json();
  return tokenJson.access_token;
}

async function fetchTargetTokens({ supabaseUrl, supabaseKey, target, studentId }) {
  let queryUrl = `${supabaseUrl}/rest/v1/fast_device_tokens?select=fcm_token,platform`;
  if (target === 'admin') {
    queryUrl += `&user_role=in.(ADMIN,OFFICER)`;
  } else if (studentId) {
    const encodedId = encodeURIComponent(String(studentId).trim());
    queryUrl += `&stud_id=eq.${encodedId}`;
  } else {
    return [];
  }

  const res = await fetch(queryUrl, {
    headers: {
      apikey: supabaseKey,
      Authorization: `Bearer ${supabaseKey}`,
      'Content-Type': 'application/json',
    },
  });

  if (!res.ok) {
    const text = await res.text();
    throw new Error(`Supabase token lookup failed (${res.status}): ${text}`);
  }

  const rows = await res.json();
  return Array.isArray(rows) ? rows.filter((r) => r && r.fcm_token) : [];
}

module.exports = async function handler(req, res) {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'POST, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type');

  if (req.method === 'OPTIONS') {
    return res.status(200).end();
  }
  if (req.method !== 'POST') {
    return res.status(405).json({ error: 'Method not allowed' });
  }

  const serviceAccountRaw = process.env.FIREBASE_SERVICE_ACCOUNT_JSON;
  const supabaseUrl = process.env.SUPABASE_URL;
  const supabaseKey = process.env.SUPABASE_SERVICE_ROLE_KEY || process.env.SUPABASE_ANON_KEY;

  if (!serviceAccountRaw || !supabaseUrl || !supabaseKey) {
    return res.status(200).json({
      sent: 0,
      configured: false,
      message:
        'Remote FCM relay skipped (set FIREBASE_SERVICE_ACCOUNT_JSON, SUPABASE_URL, and SUPABASE_ANON_KEY in Vercel to enable background remote push).',
    });
  }

  try {
    const body = typeof req.body === 'string' ? JSON.parse(req.body) : req.body || {};
    const title = String(body.title || 'FASTER Alert');
    const messageBody = String(body.body || '');
    const target = String(body.target || 'user');
    const eventType = String(body.eventType || 'alert');
    const studentId = body.studentId ? String(body.studentId) : '';
    const eventKey = body.eventKey ? String(body.eventKey) : `${target}:${eventType}:${Date.now()}`;

    const serviceAccount = JSON.parse(serviceAccountRaw);
    const projectId = serviceAccount.project_id;

    const tokens = await fetchTargetTokens({
      supabaseUrl,
      supabaseKey,
      target,
      studentId,
    });

    if (tokens.length === 0) {
      return res.status(200).json({ sent: 0, configured: true, message: 'No registered tokens found.' });
    }

    const accessToken = await getGoogleAccessToken(serviceAccount);
    const fcmEndpoint = `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`;

    let sentCount = 0;
    const errors = [];

    for (const row of tokens) {
      const fcmPayload = {
        message: {
          token: row.fcm_token,
          notification: {
            title,
            body: messageBody,
          },
          data: {
            title,
            body: messageBody,
            target,
            event_type: eventType,
            event_key: eventKey,
            ...(body.data || {}),
          },
          android: {
            priority: 'HIGH',
            notification: {
              channel_id: 'faster_emergency_alerts_v2',
              icon: 'ic_faster_notification',
              color: '#DF0D18',
              sound: 'default',
            },
          },
          webpush: {
            headers: { Urgency: 'high' },
            notification: {
              title,
              body: messageBody,
              icon: '/icons/faster_notification_icon.png',
              badge: '/icons/faster_notification_icon.png',
              requireInteraction: true,
            },
          },
        },
      };

      const sendRes = await fetch(fcmEndpoint, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${accessToken}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify(fcmPayload),
      });

      if (sendRes.ok) {
        sentCount += 1;
      } else {
        const errText = await sendRes.text();
        errors.push({ platform: row.platform, status: sendRes.status, error: errText });
      }
    }

    return res.status(200).json({
      configured: true,
      sent: sentCount,
      attempted: tokens.length,
      errors: errors.length > 0 ? errors : undefined,
    });
  } catch (err) {
    return res.status(500).json({
      error: err instanceof Error ? err.message : String(err),
    });
  }
};
