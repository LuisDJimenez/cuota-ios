import json,sys,datetime as D,zlib,struct,base64
t=D.date.today(); d=lambda k:(t+D.timedelta(k)).isoformat()
def png():
    w=60; raw=b''.join(b'\0'+b''.join(bytes((40+3*x,90+2*y,220)) for x in range(w)) for y in range(w))
    c=lambda k,b:struct.pack('>I',len(b))+k+b+struct.pack('>I',zlib.crc32(k+b))
    return base64.b64encode(b'\x89PNG\r\n\x1a\n'+c(b'IHDR',struct.pack('>IIBBBBB',w,w,8,2,0,0,0))+c(b'IDAT',zlib.compress(raw))+c(b'IEND',b'')).decode()
old='2020-01-01'
def s(n,p,k,icon,**x): return dict(name=n,price=p,date=d(k),icon=icon,since=old,**x)
json.dump([s('Demo Music',10.99,-7,'headphones'),s('Demo Gym',35,-3,'dumbbell.fill',auto=False),s('Demo Drive',2.99,-16,'externaldrive.fill'),
 s('Demo Rides',9.99,4,'car.fill'),s('Demo Films',15.49,4,'play.rectangle.fill',img=png()),s('Demo Game',14.99,6,'gamecontroller.fill',trial=True),
 s('Demo News Magazine Weekly',4,0,'book.fill',unit='month'),s('Demo Phone',20,5,'iphone'),s('Demo Wifi',50,5,'wifi'),s('Demo Shield',3,5,'shield.fill'),
 s('Demo Health',None,7,'heart.fill'),s('Demo Old',8,-40,'leaf.fill',ended=d(-20))],open(sys.argv[1],'w'))
