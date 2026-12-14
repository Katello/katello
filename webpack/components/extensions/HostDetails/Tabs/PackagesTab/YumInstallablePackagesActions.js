import { API_OPERATIONS, get } from 'foremanReact/redux/API';
import katelloApi from '../../../../../services/api';
import { hostYumInstallablePackagesKey } from './YumInstallablePackagesConstants';

export const getHostYumInstallablePackages = (hostId, params) => get({
  type: API_OPERATIONS.GET,
  key: hostYumInstallablePackagesKey(hostId),
  url: katelloApi.getApiUrl('/packages'),
  params: {
    ...params,
    host_id: hostId,
    packages_restrict_not_installed: true,
    packages_restrict_applicable: false,
    packages_restrict_latest: true,
  },
});
export default getHostYumInstallablePackages;

