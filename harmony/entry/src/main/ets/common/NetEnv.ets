import { connection } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';

interface Candidate {
  handle: connection.NetHandle;
  score: number;
  wifi: boolean;
  addrs: string;
}

/**
 * 错题训练只跟局域网里的 NAS 说话。手机同时开着「移动数据 + Wi-Fi」时，
 * 应用的默认网络可能是蜂窝网（走运营商 NAT 根本到不了 192.168.x.x），
 * 也可能选中 Wi-Fi Direct / 虚拟网卡之类的「假 Wi-Fi」。
 *
 * 所以启动时挑一个「Wi-Fi 且带局域网 IP」的网络，把应用绑上去（setAppNet）。
 */
export class NetEnv {
  private static tried: boolean = false;
  private static boundNetId: number = -1;

  static ensureWifiBound(): void {
    if (NetEnv.tried) {
      return;
    }
    NetEnv.tried = true;
    try {
      const nets = connection.getAllNetsSync();
      let best: Candidate | undefined = undefined;
      for (const handle of nets) {
        let score = 0;
        let wifi = false;
        let addrs = '';
        try {
          const caps = connection.getNetCapabilitiesSync(handle);
          if (caps.bearerTypes !== undefined &&
            caps.bearerTypes.indexOf(connection.NetBearType.BEARER_WIFI) >= 0) {
            score += 4;
            wifi = true;
          }
          const props = connection.getConnectionPropertiesSync(handle);
          for (const la of props.linkAddresses) {
            const ip = la.address.address;
            addrs = addrs === '' ? ip : `${addrs},${ip}`;
            if (NetEnv.isPrivateV4(ip)) {
              score += 3;
            } else if (ip.indexOf(':') < 0) {
              score += 1;
            }
          }
        } catch (err) {
          // 个别网卡读不到属性就跳过
          continue;
        }
        console.info(`Cuoti net id=${handle.netId} wifi=${wifi} addrs=${addrs} score=${score}`);
        if (best === undefined || score > best.score) {
          best = { handle: handle, score: score, wifi: wifi, addrs: addrs };
        }
      }
      if (best === undefined || best.score <= 0) {
        console.info('Cuoti no suitable network to bind');
        return;
      }
      const target = best;
      console.info(`Cuoti binding to netId=${target.handle.netId} addrs=${target.addrs}`);
      connection.setAppNet(target.handle).then(() => {
        NetEnv.boundNetId = target.handle.netId;
        console.info(`Cuoti bound to netId=${target.handle.netId}`);
      }).catch((err: BusinessError) => {
        console.error(`Cuoti setAppNet failed code=${err.code} msg=${err.message}`);
      });
    } catch (err) {
      const e = err as BusinessError;
      console.error(`Cuoti ensureWifiBound failed code=${e.code} msg=${e.message}`);
    }
  }

  private static isPrivateV4(ip: string): boolean {
    if (ip.indexOf('192.168.') === 0) {
      return true;
    }
    if (ip.indexOf('10.') === 0) {
      return true;
    }
    if (ip.indexOf('172.16.') === 0 || ip.indexOf('172.17.') === 0 ||
      ip.indexOf('172.18.') === 0 || ip.indexOf('172.19.') === 0 ||
      ip.indexOf('172.2') === 0 || ip.indexOf('172.3') === 0) {
      return true;
    }
    return false;
  }

  /** 网络变了（连不上）时允许下次重试重新绑定。 */
  static reset(): void {
    NetEnv.tried = false;
    NetEnv.boundNetId = -1;
  }

  static boundTo(): number {
    return NetEnv.boundNetId;
  }
}
