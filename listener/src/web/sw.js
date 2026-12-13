self.addEventListener('push',event=>{
  const kind=event.data?.json()?.kind;
  event.waitUntil(self.registration.showNotification('Assignment Sync',{
    body:kind==='test'?'Deadline alerts are on.':kind==='changed'?'A deadline changed. Open to review.':'A new assignment is due. Open to review.',
    icon:'/icon.png'
  }));
});
self.addEventListener('notificationclick',event=>{
  event.notification.close();
  event.waitUntil(self.clients.openWindow('/'));
});
