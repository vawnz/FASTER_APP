// FASTER Firebase Cloud Messaging Background Service Worker (Vercel Web App)
// Handles background push notifications when the FASTER web tab is minimized or closed.
importScripts('https://www.gstatic.com/firebasejs/10.14.1/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.14.1/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyCXNvWk2EI60YyxGxlvN8sLwxjGx3FdP_4',
  appId: '1:190190065204:web:ddfbac322e82682d839c61',
  messagingSenderId: '190190065204',
  projectId: 'sample-be6aa',
  authDomain: 'sample-be6aa.firebaseapp.com',
  storageBucket: 'sample-be6aa.firebasestorage.app',
});

const messaging = firebase.messaging();

messaging.onBackgroundMessage((payload) => {
  const title =
    (payload.notification && payload.notification.title) ||
    (payload.data && payload.data.title) ||
    'FASTER Emergency Alert';
  const body =
    (payload.notification && payload.notification.body) ||
    (payload.data && payload.data.body) ||
    'Open FASTER for live emergency details.';

  const options = {
    body,
    icon: '/icons/faster_notification_icon.png',
    badge: '/icons/faster_notification_icon.png',
    requireInteraction: true,
    vibrate: [250, 120, 250],
    tag: (payload.data && payload.data.event_key) || 'faster-alert',
    renotify: true,
    data: payload.data || {},
  };

  return self.registration.showNotification(title, options);
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then((clientList) => {
      for (const client of clientList) {
        if ('focus' in client) {
          return client.focus();
        }
      }
      if (clients.openWindow) {
        return clients.openWindow('/');
      }
      return undefined;
    })
  );
});
