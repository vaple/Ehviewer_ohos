import httpClientTest from './HttpClient.test';
import dbTest from './Db.test';
import servicesTest from './Services.test';
import schemaTest from './Schema.test';
import galleryDaosTest from './GalleryDaos.test';
import otherDaosTest from './OtherDaos.test';
import ehClientTest from './EhClient.test';
import ehClientDetailTest from './EhClientDetail.test';
import readerPageTest from './ReaderPage.test';
import persistenceReadbackTest from './PersistenceReadback.test';
import localTests from './local/List.test';

export default function testsuite() {
  httpClientTest();
  dbTest();
  servicesTest();
  schemaTest();
  galleryDaosTest();
  otherDaosTest();
  ehClientTest();
  ehClientDetailTest();
  readerPageTest();
  persistenceReadbackTest();
  // 原 entry/src/test 的本地单测（鸿蒙 PC 无 previewer，统一迁到这里跑）
  localTests();
}
